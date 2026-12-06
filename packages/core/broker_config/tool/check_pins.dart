// Checks that every server of every house is trusted by that house's pinned
// root CAs (`OMS_TLS_PINNED_CAS`), so `OMS_TLS_PINNING: enforce` cannot lock
// users out. Run before turning pinning on, and after any server CA change:
//
//   make check-pins                  # every house, uat + prod
//   make check-pins APP=benemoy      # one house
//
// Exit code 1 when a reachable host fails its pins.
import 'dart:convert';
import 'dart:io';

import 'package:broker_config/broker_config.dart';

const _skipKeys = {'OMS_CONTRACT_URL'};

Future<void> main(List<String> args) async {
  final root = _repoRoot();
  final only = args.isEmpty ? null : args.first;
  final apps =
      Directory('${root.path}/apps')
          .listSync()
          .whereType<Directory>()
          .where((d) => only == null || d.uri.pathSegments.contains(only))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  var pinFailures = 0;
  var unverified = 0;
  for (final app in apps) {
    final house = app.uri.pathSegments.where((s) => s.isNotEmpty).last;
    for (final env in const ['uat', 'prod']) {
      final file = File('${app.path}/env/$env.json');
      if (!file.existsSync()) continue;
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final mode = TlsPinningMode.parse('${json['OMS_TLS_PINNING'] ?? ''}');
      final cas = PinnedCertificateAuthorities.parseIds(
        '${json['OMS_TLS_PINNED_CAS'] ?? ''}',
      );
      final pinned = PinnedCertificateAuthorities.securityContext(cas);
      stdout.writeln(
        '\n$house/$env  pinning=${mode.name}  cas=${cas.join(',')}',
      );

      final hosts = <String>{};
      for (final entry in json.entries) {
        if (_skipKeys.contains(entry.key) || entry.value is! String) continue;
        final uri = Uri.tryParse(entry.value as String);
        if (uri == null || !const {'https', 'wss'}.contains(uri.scheme)) {
          continue;
        }
        hosts.add('${uri.host}:${uri.hasPort ? uri.port : 443}');
      }
      for (final hostPort in hosts.toList()..sort()) {
        final [host, port] = hostPort.split(':');
        final system = await _probe(host, int.parse(port), null);
        if (system.error != null) {
          unverified++;
          stdout.writeln(
            '  SKIP  $hostPort  (no valid TLS today: ${system.error})',
          );
          continue;
        }
        final result = await _probe(host, int.parse(port), pinned);
        if (result.error == null) {
          stdout.writeln('  OK    $hostPort  (${system.issuer})');
        } else {
          pinFailures++;
          stdout.writeln(
            '  FAIL  $hostPort  issuer ${system.issuer} is not under '
            '${cas.join(',')}',
          );
        }
      }
    }
  }
  stdout.writeln(
    '\n$pinFailures pin failure(s), $unverified host(s) not verifiable.',
  );
  if (unverified > 0) {
    stdout.writeln(
      'Do not enforce pinning for a house until all its hosts show OK.',
    );
  }
  exit(pinFailures == 0 ? 0 : 1);
}

Future<({String? error, String? issuer})> _probe(
  String host,
  int port,
  SecurityContext? context,
) async {
  try {
    final socket = await SecureSocket.connect(
      host,
      port,
      context: context,
      timeout: const Duration(seconds: 10),
    );
    final issuer = socket.peerCertificate?.issuer;
    socket.destroy();
    return (error: null, issuer: issuer);
  } on Object catch (e) {
    final text = '$e'.split('\n').first;
    return (
      error: text.length > 70 ? '${text.substring(0, 70)}…' : text,
      issuer: null,
    );
  }
}

Directory _repoRoot() {
  var dir = Directory.current.absolute;
  while (!File('${dir.path}/melos.yaml').existsSync() &&
      !Directory('${dir.path}/apps').existsSync()) {
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('Run from inside the repository.');
    }
    dir = parent;
  }
  return dir;
}
