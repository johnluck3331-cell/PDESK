import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('installed settings stay locked locally until unlocked', () {
    expect(
      shouldLockDesktopSettings(
        installed: true,
        manualUnlocked: false,
        staffRemoteUnlocked: false,
      ),
      isTrue,
    );
  });

  test('verified staff remote session unlocks installed Lab settings and re-locks on disconnect',
      () {
    expect(
      shouldLockDesktopSettings(
        installed: true,
        manualUnlocked: false,
        staffRemoteUnlocked: true,
      ),
      isFalse,
    );
    expect(
      shouldLockDesktopSettings(
        installed: true,
        manualUnlocked: false,
        staffRemoteUnlocked: false,
      ),
      isTrue,
    );
  });

  test('manual unlock and portable mode stay unlocked', () {
    expect(
      shouldLockDesktopSettings(
        installed: true,
        manualUnlocked: true,
        staffRemoteUnlocked: false,
      ),
      isFalse,
    );
    expect(
      shouldLockDesktopSettings(
        installed: false,
        manualUnlocked: false,
        staffRemoteUnlocked: false,
      ),
      isFalse,
    );
  });
}
