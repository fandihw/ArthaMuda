import 'package:flutter/services.dart';

const _timezoneChannel = MethodChannel('arthamuda/timezone');

Future<String> deviceTimezone() async {
  try {
    final id = await _timezoneChannel.invokeMethod<String>('get');
    if (id != null && id.trim().isNotEmpty) return id.trim();
  } catch (_) {
    // Unit test atau platform tanpa channel memakai nama zona lokal Dart.
  }
  final name = DateTime.now().timeZoneName.trim();
  return name.isEmpty ? 'UTC' : name;
}
