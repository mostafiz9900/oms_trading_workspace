// Validates every broker-house app under apps/: env profiles, brand assets,
// company profile and native identities. Never prints profile values.
//
//   fvm dart run tool/validate_apps.dart
import 'dart:convert';
import 'dart:io';

const environments = ['uat', 'prod'];

const brandAssets = {
  'OMS_BRAND_LOGO_ASSET': 'assets/brand/logo_light.svg',
  'OMS_BRAND_DARK_LOGO_ASSET': 'assets/brand/logo_dark.svg',
  'OMS_BRAND_SPLASH_ASSET': 'assets/brand/splash_light.svg',
  'OMS_BRAND_DARK_SPLASH_ASSET': 'assets/brand/splash_dark.svg',
  'OMS_BRAND_ONBOARDING_FIRST_ASSET': 'assets/brand/onboarding_first.png',
  'OMS_BRAND_ONBOARDING_SECOND_ASSET': 'assets/brand/onboarding_second.png',
  // App icon as a Flutter asset (PDF reports); same image as the launcher icon.
  'OMS_BRAND_APP_ICON_ASSET': 'assets/brand/app_icon.png',
};

const httpKeys = [
  'OMS_API_BASE_URL',
  'OMS_API_CHART_BASE_URL',
  'OMS_API_ITCH_BASE_URL',
];

const socketKeys = [
  'OMS_SOCKET_BASE_URL',
  'OMS_SOCKET_MARKET_URL',
  'OMS_SOCKET_NEWS_URL',
  'OMS_SOCKET_INDEX_URL',
  'OMS_SOCKET_MARKET_DEPTH_URL',
  'OMS_SOCKET_NEWS_TIME_SALES_URL',
];

/// Optional: CSE feeds. Absent means "CSE uses the DSE feed".
const optionalSocketKeys = [
  'OMS_CSE_SOCKET_MARKET_URL',
  'OMS_CSE_SOCKET_INDEX_URL',
  'OMS_CSE_SOCKET_MARKET_DEPTH_URL',
  'OMS_CSE_SOCKET_NEWS_TIME_SALES_URL',
];

const colorKeys = [
  'OMS_BRAND_PRIMARY_COLOR',
  'OMS_BRAND_ACCENT_COLOR',
  'OMS_BRAND_BUTTON_COLOR',
];

final _errors = <String>[];
final _warnings = <String>[];
final _androidIds = <String, String>{};
final _iosIds = <String, String>{};

void main(List<String> arguments) {
  final root = Directory(arguments.isEmpty ? 'apps' : arguments.single);
  final apps =
      root
          .listSync()
          .whereType<Directory>()
          .where(
            (dir) =>
                File('${dir.path}/lib/src/house_profile.dart').existsSync(),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (final app in apps) {
    _validateApp(app);
  }
  for (final warning in _warnings) {
    stdout.writeln('warning: $warning');
  }
  if (_errors.isNotEmpty) {
    stderr.writeln('App validation failed:');
    for (final error in _errors) {
      stderr.writeln('  - $error');
    }
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Validated ${apps.length} app(s): '
    '${apps.map((a) => _name(a.path)).join(', ')}',
  );
}

void _validateApp(Directory app) {
  final name = _name(app.path);
  final profileSource = File('${app.path}/lib/src/house_profile.dart')
      .readAsStringSync();
  final houseId = RegExp(r"houseId:\s*'([^']+)'")
      .firstMatch(profileSource)
      ?.group(1);
  _expect(houseId != null, name, 'lib/src/house_profile.dart has no houseId');
  if (profileSource.contains('TODO')) {
    _warnings.add('$name: lib/src/house_profile.dart still has TODO values');
  }

  for (final environment in environments) {
    _expect(
      File('${app.path}/lib/main_$environment.dart').existsSync(),
      name,
      'missing lib/main_$environment.dart',
    );
  }
  _expect(
    File('${app.path}/env/example.json').existsSync(),
    name,
    'missing env/example.json template',
  );

  // Env profiles are git-ignored, so they may be absent in a clean checkout.
  // Every profile that is present must be complete and consistent.
  String? houseName;
  for (final environment in environments) {
    final file = File('${app.path}/env/$environment.json');
    if (!file.existsSync()) {
      _warnings.add(
        '$name: env/$environment.json not present (copy env/example.json)',
      );
      continue;
    }
    final where = '$name/env/$environment.json';
    final env = _readJson(file, where);
    if (env == null) continue;

    _expect(
      env['OMS_ENV'] == environment,
      where,
      'OMS_ENV must be "$environment"',
    );
    _expect(
      env['OMS_HOUSE_ID'] == houseId,
      where,
      'OMS_HOUSE_ID must equal houseId in lib/src/house_profile.dart',
    );
    _expect(
      _nonEmpty(env['OMS_HOUSE_NAME']),
      where,
      'OMS_HOUSE_NAME is required',
    );
    houseName ??= env['OMS_HOUSE_NAME'] as String?;
    _expect(
      env['OMS_HOUSE_NAME'] == houseName,
      where,
      'OMS_HOUSE_NAME must be the same in every environment',
    );
    _expect(
      const {'en_US', 'bn_BD'}.contains(env['OMS_DEFAULT_LOCALE']),
      where,
      'OMS_DEFAULT_LOCALE must be en_US or bn_BD',
    );
    // API and sockets: TLS only (the contract page below may still be http).
    for (final key in httpKeys) {
      _expectUrl(env[key], where, key, const {'https'});
    }
    for (final key in socketKeys) {
      _expectUrl(env[key], where, key, const {'wss'});
    }
    for (final key in optionalSocketKeys) {
      if (env[key] == null || '${env[key]}'.isEmpty) continue;
      _expectUrl(env[key], where, key, const {'wss'});
    }
    _validateTlsPinning(env, where, environment: environment);
    for (final key in colorKeys) {
      _expect(
        env[key] is String &&
            RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(env[key] as String),
        where,
        '$key must be a #RRGGBB color',
      );
    }
    final contractUrl = env['OMS_CONTRACT_URL'];
    if (contractUrl is String && contractUrl.isNotEmpty) {
      _expectUrl(contractUrl, where, 'OMS_CONTRACT_URL', const {
        'http',
        'https',
      });
    }
    for (final entry in brandAssets.entries) {
      final path = (env[entry.key] as String?) ?? entry.value;
      _expect(
        File('${app.path}/$path').existsSync(),
        where,
        'brand asset $path is missing',
      );
    }
  }

  final androidId =
      _match(
        '${app.path}/android/app/build.gradle',
        r'''applicationId\s*=?\s*["']([^"']+)["']''',
      ) ??
      _match(
        '${app.path}/android/app/build.gradle.kts',
        r'''applicationId\s*=?\s*["']([^"']+)["']''',
      );
  final iosId = _match(
    '${app.path}/ios/Runner.xcodeproj/project.pbxproj',
    r'PRODUCT_BUNDLE_IDENTIFIER = ([A-Za-z0-9.\-]+);',
  );
  _unique(_androidIds, androidId, name, 'Android applicationId');
  _unique(_iosIds, iosId, name, 'iOS bundle id');
  _validateMainActivity(app, name);
  _validateNoBackup(app, name);
  _validateNoCleartext(app, name);
  _validateStoragePermissions(app, name);
  _validateIosPlistSecurity(app, name);
  _expect(
    File('${app.path}/android/app/google-services.json').existsSync(),
    name,
    'missing android/app/google-services.json (run flutterfire configure)',
  );
  _expect(
    File('${app.path}/ios/Runner/GoogleService-Info.plist').existsSync(),
    name,
    'missing ios/Runner/GoogleService-Info.plist (run flutterfire configure)',
  );
}

/// Biometric login (local_auth) needs the Android activity the manifest
/// starts (`.MainActivity` in the Gradle namespace) to be a
/// FlutterFragmentActivity; with FlutterActivity every fingerprint prompt
/// fails.
/// `OMS_TLS_PINNING` (off / enforce) and `OMS_TLS_PINNED_CAS` (ids of
/// `PinnedCertificateAuthorities.pems` in packages/core/broker_config — keep
/// [pinnableCas] in step). Both optional. Before enforcing: `make check-pins`.
const pinnableCas = {'isrg', 'gts'};

void _validateTlsPinning(
  Map<String, dynamic> env,
  String where, {
  required String environment,
}) {
  final mode = env['OMS_TLS_PINNING'];
  _expect(
    mode == null || const {'', 'off', 'enforce'}.contains(mode),
    where,
    'OMS_TLS_PINNING must be off or enforce',
  );
  if (environment == 'prod') {
    _expect(
      mode == 'enforce',
      where,
      'prod profiles must set OMS_TLS_PINNING to "enforce"',
    );
  }
  final cas = env['OMS_TLS_PINNED_CAS'];
  if (cas == null || '$cas'.trim().isEmpty) return;
  for (final id in '$cas'.split(',').map((id) => id.trim())) {
    _expect(
      pinnableCas.contains(id),
      where,
      'OMS_TLS_PINNED_CAS: unknown CA "$id" (known: ${pinnableCas.join(', ')})',
    );
  }
}

/// iOS Info.plist must never expose Documents/ (GetStorage.gs) to Files/Finder.
void _validateIosPlistSecurity(Directory app, String name) {
  final plistFile = File('${app.path}/ios/Runner/Info.plist');
  if (!plistFile.existsSync()) return;
  final plist = plistFile.readAsStringSync();
  _expect(
    !RegExp(r'<key>UIFileSharingEnabled</key>\s*<true\s*/>').hasMatch(plist),
    '$name/ios/Runner/Info.plist',
    'UIFileSharingEnabled must not be true (exposes Documents/GetStorage.gs)',
  );
  _expect(
    !RegExp(
      r'<key>LSSupportsOpeningDocumentsInPlace</key>\s*<true\s*/>',
    ).hasMatch(plist),
    '$name/ios/Runner/Info.plist',
    'LSSupportsOpeningDocumentsInPlace must not be true',
  );
}

void _validateMainActivity(Directory app, String name) {
  final namespace =
      _match(
        '${app.path}/android/app/build.gradle',
        r'''namespace\s*=?\s*["']([^"']+)["']''',
      ) ??
      _match(
        '${app.path}/android/app/build.gradle.kts',
        r'''namespace\s*=?\s*["']([^"']+)["']''',
      );
  if (namespace == null) {
    _errors.add('$name: could not read the Android namespace');
    return;
  }
  final sources = Directory('${app.path}/android/app/src/main');
  final activity = sources.existsSync()
      ? sources
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('/MainActivity.kt'))
            .map((f) => f.readAsStringSync())
            .where(
              (source) => RegExp(
                '^package ${RegExp.escape(namespace)}\\s*\$',
                multiLine: true,
              ).hasMatch(source),
            )
            .firstOrNull
      : null;
  _expect(
    activity != null,
    name,
    'no MainActivity.kt in package $namespace (the manifest starts .MainActivity)',
  );
  if (activity == null) return;
  _expect(
    RegExp(r'class\s+MainActivity\s*:\s*FlutterFragmentActivity\b')
        .hasMatch(activity),
    name,
    'MainActivity must extend FlutterFragmentActivity (biometric login)',
  );
}

/// Tokens, saved login data and biometric keys must not leave the phone
/// through Android cloud backup or a device-to-device transfer.
/// Trading traffic must be HTTPS / WSS only: no cleartext on Android and no
/// App Transport Security exception on iOS.
/// Old storage permissions do nothing on newer Android: each must carry a
/// maxSdkVersion so new phones never get them (OWASP L-2).
void _validateStoragePermissions(Directory app, String name) {
  final manifest = File('${app.path}/android/app/src/main/AndroidManifest.xml');
  if (!manifest.existsSync()) return;
  final permissions = RegExp(
    r'<uses-permission[^>]*(READ|WRITE)_EXTERNAL_STORAGE[^>]*>',
  ).allMatches(manifest.readAsStringSync());
  for (final permission in permissions) {
    _expect(
      permission[0]!.contains('android:maxSdkVersion='),
      name,
      '${permission[1]}_EXTERNAL_STORAGE needs android:maxSdkVersion',
    );
  }
}

void _validateNoCleartext(Directory app, String name) {
  final manifest = File('${app.path}/android/app/src/main/AndroidManifest.xml');
  if (manifest.existsSync()) {
    _expect(
      manifest.readAsStringSync().contains(
        'android:usesCleartextTraffic="false"',
      ),
      name,
      'AndroidManifest.xml must set android:usesCleartextTraffic="false"',
    );
  }
  final plist = File('${app.path}/ios/Runner/Info.plist');
  if (plist.existsSync()) {
    _expect(
      !plist.readAsStringSync().contains('NSAllowsArbitraryLoads'),
      name,
      'ios/Runner/Info.plist must not set NSAllowsArbitraryLoads (ATS)',
    );
  }
}

void _validateNoBackup(Directory app, String name) {
  final manifest = File('${app.path}/android/app/src/main/AndroidManifest.xml');
  if (!manifest.existsSync()) {
    _errors.add('$name: missing android/app/src/main/AndroidManifest.xml');
    return;
  }
  final source = manifest.readAsStringSync();
  _expect(
    source.contains('android:allowBackup="false"'),
    name,
    'AndroidManifest.xml must set android:allowBackup="false"',
  );
  _expect(
    source.contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    name,
    'AndroidManifest.xml must set android:dataExtractionRules '
    '(device transfers ignore allowBackup on Android 12+)',
  );
  for (final permission in ['ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION']) {
    _expect(
      RegExp('android\\.permission\\.$permission"\\s+tools:node="remove"')
          .hasMatch(source),
      name,
      'AndroidManifest.xml must remove $permission (added by safe_device)',
    );
  }
  final rules = File(
    '${app.path}/android/app/src/main/res/xml/data_extraction_rules.xml',
  );
  _expect(
    rules.existsSync() &&
        rules.readAsStringSync().contains('<device-transfer>'),
    name,
    'res/xml/data_extraction_rules.xml must exclude device transfers',
  );
}

void _unique(Map<String, String> seen, String? id, String app, String label) {
  if (id == null) {
    _errors.add('$app: could not read $label');
    return;
  }
  final other = seen[id];
  _expect(other == null, app, '$label is also used by "$other"');
  seen[id] = app;
}

String? _match(String path, String pattern) {
  final file = File(path);
  if (!file.existsSync()) return null;
  return RegExp(pattern).firstMatch(file.readAsStringSync())?.group(1);
}

Map<String, dynamic>? _readJson(File file, String where) {
  try {
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is Map<String, dynamic>) return decoded;
    _errors.add('$where: root must be a JSON object');
  } on FormatException catch (error) {
    _errors.add('$where: invalid JSON (${error.message})');
  }
  return null;
}

void _expectUrl(Object? value, String where, String key, Set<String> schemes) {
  final uri = value is String ? Uri.tryParse(value) : null;
  _expect(
    uri != null && uri.hasAuthority && schemes.contains(uri.scheme),
    where,
    '$key must be an absolute ${schemes.join('/')} URL',
  );
}

void _expect(bool condition, String where, String message) {
  if (!condition) _errors.add('$where: $message');
}

bool _nonEmpty(Object? value) => value is String && value.trim().isNotEmpty;

String _name(String path) => path.split(Platform.pathSeparator).last;
