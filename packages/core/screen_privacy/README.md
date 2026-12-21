# screen_privacy

Native switch used by `oms_shared` (`ScreenPrivacyService`) to hide sensitive
screens: Android `FLAG_SECURE`; iOS blur cover in the app switcher and while
the screen is recorded or mirrored. The app decides which screens are secure.
