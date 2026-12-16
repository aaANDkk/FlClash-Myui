import 'dart:isolate';
import 'dart:typed_data';

import 'package:fl_clash/core/api/channels/ffi_channel.dart';

/// A Core that opens every session as [session]; 0 refuses it.
class FakeConcordLibrary implements ConcordLibrary {
  final int session;

  const FakeConcordLibrary({this.session = 1});

  @override
  bool initialize() => true;

  @override
  int open(SendPort port) => session;

  @override
  bool send(int session, Uint8List frame) => session != 0;

  @override
  void close(int session) {}
}
