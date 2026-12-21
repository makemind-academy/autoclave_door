import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mcp_server/mcp_server.dart';

import 'serve_bundle.dart';

/// autoclave_server — the steam autoclave of a dental clinic.
///
/// Opening an autoclave door under pressure, or on steam still above 80 °C,
/// scalds the person standing at it. A lock decided by the screen fails the
/// day the screen is wrong or the message is late. So the autoclave
/// controller itself keeps the door locked until the chamber is at 0.0 bar
/// and below 80 °C, and refuses an open before that naming both readings.
/// The screen asks and shows the controller's own answers. The controller is
/// `../autoclave/autoclave`, a C stand-in — there is no hardware.
void main(List<String> args) async {
  // Relative paths below are the server folder's, wherever the server is started from.
  Directory.current = File.fromUri(Platform.script).parent.parent;
  const config = McpServerConfig(
    name: 'Autoclave Door',
    version: '1.0.0',
    capabilities: ServerCapabilities(
      tools: ToolsCapability(listChanged: true),
      resources: ResourcesCapability(listChanged: true, subscribe: true),
    ),
  );
  final server = McpServer.createServer(config);
  final clinic = AutoclaveServer(server)..register();
  registerBundleUi(server, '../autoclave_door.mbd');
  final transport = McpServer.createStdioTransport().get();
  server.connect(transport);
  await clinic.start('../autoclave/autoclave');
  // A stdio server lives as long as its client: when the client closes
  // the connection, the process ends with it.
  await transport.onClose;
  exit(0);
}

class AutoclaveServer {
  AutoclaveServer(this.server);

  final Server server;

  static const _uri = 'clinic://autoclave';

  late Process _proc;
  Map? _last;
  final _log = <String>[];

  Future<void> start(String path) async {
    _proc = await Process.start(path, const []);
    _proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final m = jsonDecode(line) as Map;
      if (m.containsKey('event')) {
        _log.add('autoclave: ${(m['event'] as String).replaceAll(' C', ' °C')}');
      } else {
        _last = m;
      }
      server.notifyResourceUpdated(_uri);
    });
  }

  Map<String, Object> state() {
    final m = _last;
    final locked = m?['locked'] == true;
    return {
      'status': m == null
          ? 'waiting for the controller'
          : locked
              ? 'DOOR LOCKED · ${m['phase']}'
              : m['door'] == 'open'
                  ? 'door open'
                  : 'door unlocked',
      'locked': locked,
      'chamber': m == null ? '' : 'chamber ${(m['bar'] as num).toStringAsFixed(1)} bar · ${m['c']} °C',
      'log': [for (final l in _log) {'line': l}],
      'source': 'C stand-in controller and chamber, no hardware',
    };
  }

  void register() {
    server.addResource(
      uri: _uri,
      name: 'Autoclave',
      description: 'Door lock, chamber pressure and temperature, and the controller log',
      mimeType: 'application/json',
      handler: (uri, params) async => ReadResourceResult(contents: [
        ResourceContentInfo(uri: _uri, mimeType: 'application/json', text: jsonEncode(state())),
      ]),
    );
    void command(String name, String description, String line) {
      server.addTool(
        name: name,
        description: description,
        inputSchema: const {'type': 'object', 'properties': {}},
        handler: (args) async {
          if (line.isNotEmpty) _proc.stdin.writeln(line);
          return CallToolResult(content: [TextContent(text: jsonEncode(state()))]);
        },
      );
    }

    command('ac.state', 'The autoclave, as the resource shows it', '');
    command('ac.cycle', 'Seal the door and run a sterilising cycle', 'cycle');
    command('ac.vent', 'End the cycle: let the pressure down', 'vent');
    command('ac.open', 'Ask the controller to open the door', 'open');
    command('ac.close', 'Close the door', 'close');
  }
}
