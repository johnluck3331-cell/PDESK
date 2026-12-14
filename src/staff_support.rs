#[cfg(feature = "flutter")]
use base::{
    config::keys,
    message_proto::{message, LoginRequest, Message},
};
use base::message_proto::PeerInfo;
use hbb_common::{config::LocalConfig, log, rendezvous_proto::ConnType};
use serde_json::{json, Map, Value};

const PASSWORD_KIND: &str = "parsidesk_permanent_password";

pub(crate) fn set_password_kind(pi: &mut PeerInfo, permanent: bool) {
    let mut additions: Map<String, Value> =
        serde_json::from_str(&pi.platform_additions).unwrap_or_default();
    additions.insert(PASSWORD_KIND.into(), json!(permanent));
    match serde_json::to_string(&additions) {
        Ok(value) => pi.platform_additions = value,
        Err(error) => log::error!("Failed to serialize staff authentication metadata: {error}"),
    }
}

fn password_preference(staff: bool, id: &str, conn_type: ConnType, pi: &PeerInfo) -> Option<bool> {
    if !staff || conn_type != ConnType::DEFAULT_CONN || !numeric_peer(id) {
        return None;
    }
    let additions: Value = serde_json::from_str(&pi.platform_additions).ok()?;
    additions.get(PASSWORD_KIND)?.as_bool()
}

pub(crate) fn remember_password(id: &str, conn_type: ConnType, pi: &PeerInfo) -> Option<bool> {
    let staff = !LocalConfig::get_option("staff-username").is_empty()
        && LocalConfig::get_option("staff-mode") != "lab"
        && !LocalConfig::get_option("staff-help-token").is_empty();
    password_preference(staff, id, conn_type, pi)
}

fn numeric_peer(id: &str) -> bool {
    (6..=10).contains(&id.len()) && id.bytes().all(|c| c.is_ascii_digit())
}

#[cfg(feature = "flutter")]
pub(crate) fn session_connected(id: &str, session_id: u64, pi: &PeerInfo) {
    if numeric_peer(id) {
        crate::flutter::push_global_event(
            crate::flutter::APP_TYPE_MAIN,
            json!({
                "name": "staff-support-connected",
                "id": id,
                "session_id": session_id.to_string(),
                "hostname": pi.hostname,
            })
            .to_string(),
        );
    }
}

#[cfg(feature = "flutter")]
pub(crate) fn session_disconnected(id: &str, session_id: u64) {
    if numeric_peer(id) {
        crate::flutter::push_global_event(
            crate::flutter::APP_TYPE_MAIN,
            json!({
                "name": "staff-support-disconnected",
                "id": id,
                "session_id": session_id.to_string(),
            })
            .to_string(),
        );
    }
}

#[cfg(feature = "flutter")]
async fn approval_request(path: &str, body: Value, token: Option<&str>) -> Option<Value> {
    use hbb_common::bail;
    use std::time::Duration;

    let request = async {
        let builder = reqwest::Client::builder()
            .use_rustls_tls()
            .https_only(true)
            .redirect(reqwest::redirect::Policy::none())
            .timeout(Duration::from_secs(3));
        #[cfg(any(target_os = "android", target_os = "ios"))]
        let builder = builder.use_preconfigured_tls(hbb_common::verifier::client_config(false)?);
        let client = builder.build()?;
        let mut request = client
            .post(format!("https://desk.parsipol.com/help/api/support/{path}"))
            .json(&body);
        if let Some(token) = token {
            request = request.bearer_auth(token);
        }
        let mut response = request.send().await?;
        if !response.status().is_success() {
            return Ok(None);
        }
        let mut bytes = Vec::new();
        while let Some(chunk) = response.chunk().await? {
            if bytes.len() + chunk.len() > 4096 {
                bail!("Staff approval response is too large");
            }
            bytes.extend_from_slice(&chunk);
        }
        Ok::<Option<Value>, hbb_common::anyhow::Error>(Some(serde_json::from_slice(&bytes)?))
    };
    match hbb_common::tokio::time::timeout(Duration::from_secs(3), request).await {
        Ok(Ok(data)) => data,
        _ => {
            hbb_common::throttled_log!(
                Duration::from_secs(60),
                warn,
                "Staff approval server unavailable; keeping normal approval"
            );
            None
        }
    }
}

fn valid_ticket(ticket: &str) -> bool {
    ticket.len() == 64
        && ticket
            .bytes()
            .all(|c| c.is_ascii_digit() || (b'a'..=b'f').contains(&c))
}

#[cfg(feature = "flutter")]
fn active_lab_id() -> Option<u32> {
    hbb_common::config::Config::get_option(keys::OPTION_STAFF_LAB_ID)
        .parse::<u32>()
        .ok()
        .filter(|id| *id > 0)
}

#[cfg(any(feature = "flutter", test))]
lazy_static::lazy_static! {
    static ref STAFF_VERIFIED_CONNS: std::sync::Mutex<Vec<i32>> = Default::default();
}

#[cfg(any(feature = "flutter", test))]
pub(crate) struct VerifiedStaffConn(i32);

#[cfg(any(feature = "flutter", test))]
impl VerifiedStaffConn {
    pub(crate) fn new(conn_id: i32) -> Self {
        let mut conns = STAFF_VERIFIED_CONNS.lock().unwrap();
        if !conns.contains(&conn_id) {
            conns.push(conn_id);
        }
        Self(conn_id)
    }
}

#[cfg(any(feature = "flutter", test))]
impl Drop for VerifiedStaffConn {
    fn drop(&mut self) {
        STAFF_VERIFIED_CONNS
            .lock()
            .unwrap()
            .retain(|&id| id != self.0);
    }
}

#[cfg(any(feature = "flutter", test))]
fn should_allow_remote_modify(
    lab_id: Option<u32>,
    remote_conn_ids: &[i32],
    verified_conn_ids: &[i32],
) -> Option<bool> {
    lab_id.filter(|id| *id > 0)?;
    if !remote_conn_ids.is_empty()
        && remote_conn_ids
            .iter()
            .all(|id| verified_conn_ids.contains(id))
    {
        Some(true)
    } else {
        None
    }
}

#[cfg(all(feature = "flutter", not(any(target_os = "android", target_os = "ios"))))]
pub(crate) fn remote_modify_override() -> Option<bool> {
    let lab_id = active_lab_id()?;
    let remote_conn_ids: Vec<i32> = crate::server::AUTHED_CONNS
        .lock()
        .unwrap()
        .iter()
        .filter(|c| c.conn_type == crate::server::AuthConnType::Remote)
        .map(|c| c.conn_id)
        .collect();
    let verified_conn_ids = STAFF_VERIFIED_CONNS.lock().unwrap();
    should_allow_remote_modify(Some(lab_id), &remote_conn_ids, &verified_conn_ids)
}

#[cfg(feature = "flutter")]
pub(crate) async fn add_login_ticket(mut message: Message, challenge: &str) -> Message {
    if let Some(message::Union::LoginRequest(lr)) = message.union.as_mut() {
        let token = LocalConfig::get_option("staff-help-token");
        if lr.union.is_none()
            && !challenge.is_empty()
            && numeric_peer(&lr.username)
            && !LocalConfig::get_option("staff-username").is_empty()
            && LocalConfig::get_option("staff-mode") != "lab"
            && !token.is_empty()
        {
            if let Some(response) = approval_request(
                "authorize",
                json!({"id": lr.username, "challenge": challenge}),
                Some(&token),
            )
            .await
            {
                if response["ok"] == true {
                    if let Some(ticket) = response["ticket"].as_str().filter(|t| valid_ticket(t)) {
                        lr.staff_support_ticket = ticket.into();
                    }
                }
            }
        }
    }
    message
}

#[cfg(feature = "flutter")]
pub(crate) async fn verify_login_ticket(lr: &LoginRequest, challenge: &str) -> bool {
    let Some(lab_id) = active_lab_id() else {
        return false;
    };
    if lr.union.is_some()
        || !numeric_peer(&lr.username)
        || !valid_ticket(&lr.staff_support_ticket)
    {
        return false;
    }
    approval_request(
        "verify",
        json!({"id": lr.username, "challenge": challenge, "ticket": lr.staff_support_ticket, "lab_id": lab_id}),
        None,
    )
    .await
    .map(|response| response["ok"] == true)
    .unwrap_or(false)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn staff_remembers_only_host_confirmed_permanent_passwords() {
        let mut pi = PeerInfo::new();
        assert_eq!(
            password_preference(true, "123456789", ConnType::DEFAULT_CONN, &pi),
            None
        );
        set_password_kind(&mut pi, true);
        assert_eq!(
            password_preference(true, "123456789", ConnType::DEFAULT_CONN, &pi),
            Some(true)
        );
        set_password_kind(&mut pi, false);
        assert_eq!(
            password_preference(true, "123456789", ConnType::DEFAULT_CONN, &pi),
            Some(false)
        );
        assert_eq!(
            password_preference(false, "123456789", ConnType::DEFAULT_CONN, &pi),
            None
        );
        assert_eq!(
            password_preference(true, "192.168.1.1", ConnType::DEFAULT_CONN, &pi),
            None
        );
    }

    #[test]
    fn staff_approval_requires_an_opaque_ticket() {
        assert!(valid_ticket(&"a1".repeat(32)));
        assert!(!valid_ticket("staff"));
        assert!(!valid_ticket(&"G".repeat(64)));
        assert!(!valid_ticket(&"a".repeat(63)));
    }

    #[test]
    fn authentication_metadata_preserves_existing_capabilities() {
        let mut pi = PeerInfo::new();
        pi.platform_additions = json!({"is_installed": true}).to_string();
        set_password_kind(&mut pi, true);
        let additions: Value = serde_json::from_str(&pi.platform_additions).unwrap();
        assert_eq!(additions["is_installed"], true);
        assert_eq!(additions[PASSWORD_KIND], true);
    }

    #[test]
    fn staff_remote_modify_requires_lab_and_all_verified_remote_conns() {
        assert_eq!(should_allow_remote_modify(None, &[1], &[1]), None);
        assert_eq!(should_allow_remote_modify(Some(0), &[1], &[1]), None);
        assert_eq!(should_allow_remote_modify(Some(42), &[], &[1]), None);
        assert_eq!(should_allow_remote_modify(Some(42), &[1], &[1]), Some(true));
        assert_eq!(should_allow_remote_modify(Some(42), &[1, 2], &[1]), None);
        assert_eq!(
            should_allow_remote_modify(Some(42), &[1, 2], &[1, 2]),
            Some(true)
        );
    }

    #[test]
    fn verified_staff_conn_guard_registers_and_cleans_up_on_drop() {
        let conn_id = 9001;
        {
            let _guard = VerifiedStaffConn::new(conn_id);
            assert!(STAFF_VERIFIED_CONNS.lock().unwrap().contains(&conn_id));
        }
        assert!(!STAFF_VERIFIED_CONNS.lock().unwrap().contains(&conn_id));
    }
}
