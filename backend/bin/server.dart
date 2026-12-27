import 'dart:io';

import 'package:dhare_sms_backend/dhare_sms_backend.dart';

Future<void> main() async {
  final BackendConfig config;
  try {
    config = BackendConfig.fromEnvironment();
  } on StateError catch (e) {
    stderr.writeln('Backend configuration refused startup: ${e.message}');
    exitCode = 2;
    return;
  }

  final DhareBackendServer server = DhareBackendServer(config: config);
  final int boundPort;
  final String boundHost;
  try {
    boundHost = config.resolveValidatedBindHost();
    boundPort = await server.start();
  } on StateError catch (e) {
    stderr.writeln('Backend configuration refused startup: ${e.message}');
    exitCode = 2;
    return;
  } on SqliteStorageException catch (e) {
    stderr.writeln('Backend persistence failed startup: ${e.message}');
    exitCode = 2;
    return;
  } on SocketException catch (e) {
    stderr.writeln('Backend failed to bind network socket: ${e.message}');
    exitCode = 2;
    return;
  }

  stdout.writeln(
    'Dhare SMS Backend listening on http://$boundHost:$boundPort '
    '(env=${config.environment.name}, '
    'auth_required=${config.requiresClientAuth}, '
    'credentials_configured=${config.hasNaraRouterCredentials}, '
    'model=${config.defaultModel}, '
    'db=${config.sqliteDbPath})',
  );

  bool shuttingDown = false;
  Future<void> shutdown(ProcessSignal _) async {
    if (shuttingDown) {
      return;
    }
    shuttingDown = true;
    stdout.writeln('Dhare SMS Backend shutting down...');
    await server.stop();
    stdout.writeln('Dhare SMS Backend shutdown complete.');
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
