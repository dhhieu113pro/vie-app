import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef NativeTurboStream = ({Stream<Uint8List> pcm, void Function() cancel});

/// A single worker owns the native reader and its resident model sessions.
class NativeReader {
  NativeReader(this.modelsRoot);

  final Directory modelsRoot;
  late final _entry = _start();
  int _nextStream = 0;

  Future<({SendPort commands, int handle})> _start() async {
    final startup = ReceivePort();
    try {
      await Isolate.spawn(_readerWorker, (startup.sendPort, modelsRoot.path));
      final message = await startup.first;
      if (message is String) throw StateError(message);
      final (commands, handle) = message as (SendPort, int);
      return (commands: commands, handle: handle);
    } finally {
      startup.close();
    }
  }

  Future<Object?> _request(String operation, List<Object?> arguments) async {
    final worker = await _entry;
    final responses = ReceivePort();
    try {
      worker.commands.send((operation, arguments, responses.sendPort));
      final (value, error) = await responses.first as (Object?, String?);
      if (error != null) throw StateError(error);
      return value;
    } finally {
      responses.close();
    }
  }

  Future<double> synthesize({
    required String model,
    required String text,
    required String output,
    required double speed,
    String? voice,
    String? language,
  }) async => await _request('synthesize', [
    model,
    text,
    voice,
    language,
    speed,
    output,
  ]) as double;

  /// Pure cache-key derivation; it does not start the synthesis isolate.
  String? replayKey(Map<String, Object?> input) {
    try {
      return using((arena) {
        final request = jsonEncode(input).toNativeUtf8(allocator: arena);
        final key = _NativeBindings.replayKey(request);
        if (key == nullptr) return null;
        try {
          return key.toDartString();
        } finally {
          _NativeBindings.free(key);
        }
      });
    } on ArgumentError {
      // Compatibility with manually staged older runtime binaries.
      return null;
    }
  }

  Future<List<dynamic>> voices(String model) async =>
      jsonDecode(await _request('voices', [model]) as String) as List<dynamic>;

  Future<void> enroll(String model, String id, String label, String wav) async {
    await _request('enroll', [model, id, label, wav]);
  }

  NativeTurboStream streamTurbo(String text, String? voice) {
    final id = ++_nextStream;
    var cancelled = false;
    int? handle;
    final responses = ReceivePort();
    Future<void> send(StreamController<Uint8List> output) async {
      try {
        final worker = await _entry;
        if (cancelled) throw StateError('Turbo stream cancelled');
        handle = worker.handle;
        worker.commands.send(('stream', [text, voice, id], responses.sendPort));
        await for (final message in responses) {
          if (message is TransferableTypedData) {
            output.add(message.materialize().asUint8List());
          } else {
            final (_, error) = message as (Object?, String?);
            if (error != null) throw StateError(error);
            break;
          }
        }
        if (cancelled) throw StateError('Turbo stream cancelled');
      } catch (error, stack) {
        output.addError(error, stack);
      } finally {
        responses.close();
        await output.close();
      }
    }

    void cancel() {
      if (cancelled) return;
      cancelled = true;
      if (handle case final address?) {
        _NativeBindings.cancelStream(Pointer<Void>.fromAddress(address), id);
      }
      responses.close();
    }

    late final StreamController<Uint8List> output;
    output = StreamController<Uint8List>(
      onListen: () => unawaited(send(output)),
      onCancel: cancel,
    );
    return (pcm: output.stream, cancel: cancel);
  }
}

typedef _NativeOpen = Pointer<Void> Function(
  Pointer<Utf8>,
  Pointer<Pointer<Utf8>>,
);
typedef _NativeSynthesize = Int32 Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Float,
  Pointer<Utf8>,
  Pointer<Double>,
  Pointer<Pointer<Utf8>>,
);
typedef _DartSynthesize = int Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  double,
  Pointer<Utf8>,
  Pointer<Double>,
  Pointer<Pointer<Utf8>>,
);
typedef _NativeEmit = Int32 Function(Pointer<Float>, Size);
typedef _NativeStream = Int32 Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Uint64,
  Pointer<NativeFunction<_NativeEmit>>,
  Pointer<Pointer<Utf8>>,
);
typedef _DartStream = int Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  int,
  Pointer<NativeFunction<_NativeEmit>>,
  Pointer<Pointer<Utf8>>,
);
typedef _NativeVoices = Pointer<Utf8> Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Pointer<Utf8>>,
);
typedef _NativeEnroll = Int32 Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Pointer<Utf8>>,
);
typedef _DartEnroll = int Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Pointer<Utf8>>,
);

class _NativeBindings {
  static final _library = Platform.isIOS
      ? DynamicLibrary.process()
      : DynamicLibrary.open('libvieffi.so');

  static final open = _library.lookupFunction<_NativeOpen, _NativeOpen>(
    'vieneu_reader_open',
  );
  static final synthesize = _library
      .lookupFunction<_NativeSynthesize, _DartSynthesize>(
        'vieneu_reader_synthesize',
      );
  static final stream = _library.lookupFunction<_NativeStream, _DartStream>(
    'vieneu_reader_stream_turbo',
  );
  static final cancelStream = _library
      .lookupFunction<
        Void Function(Pointer<Void>, Uint64),
        void Function(Pointer<Void>, int)
      >('vieneu_reader_cancel_through', isLeaf: true);
  static final voices = _library.lookupFunction<_NativeVoices, _NativeVoices>(
    'vieneu_reader_voices',
  );
  static final enroll = _library.lookupFunction<_NativeEnroll, _DartEnroll>(
    'vieneu_reader_enroll',
  );
  static final replayKey = _library
      .lookupFunction<
        Pointer<Utf8> Function(Pointer<Utf8>),
        Pointer<Utf8> Function(Pointer<Utf8>)
      >('vieneu_reader_replay_key_v1');

  static final free = _library
      .lookupFunction<
        Void Function(Pointer<Utf8>),
        void Function(Pointer<Utf8>)
      >('vieneu_free');

  static Never fail(Pointer<Pointer<Utf8>> slot) {
    final error = slot.value;
    try {
      throw StateError(
        error == nullptr ? 'Native reader failed' : error.toDartString(),
      );
    } finally {
      if (error != nullptr) free(error);
    }
  }
}

void _readerWorker((SendPort, String) startup) {
  final (ready, root) = startup;
  final Pointer<Void> handle;
  try {
    handle = using((arena) {
      final error = arena<Pointer<Utf8>>();
      final result = _NativeBindings.open(
        root.toNativeUtf8(allocator: arena),
        error,
      );
      if (result == nullptr) _NativeBindings.fail(error);
      return result;
    });
  } catch (error) {
    ready.send(error.toString());
    return;
  }

  final commands = ReceivePort();
  ready.send((commands.sendPort, handle.address));
  commands.listen((message) {
    final (operation, arguments, reply) =
        message as (String, List<Object?>, SendPort);
    try {
      final result = using((arena) {
        final error = arena<Pointer<Utf8>>();
        Pointer<Utf8> arg(int index) {
          final value = arguments[index] as String?;
          return value?.toNativeUtf8(allocator: arena) ?? nullptr;
        }

        switch (operation) {
          case 'synthesize':
            final duration = arena<Double>();
            final status = _NativeBindings.synthesize(
              handle,
              arg(0),
              arg(1),
              arg(2),
              arg(3),
              arguments[4] as double,
              arg(5),
              duration,
              error,
            );
            if (status != 0) _NativeBindings.fail(error);
            return duration.value;
          case 'voices':
            final voices = _NativeBindings.voices(handle, arg(0), error);
            if (voices == nullptr) _NativeBindings.fail(error);
            try {
              return voices.toDartString();
            } finally {
              _NativeBindings.free(voices);
            }
          case 'enroll':
            if (_NativeBindings.enroll(
                  handle,
                  arg(0),
                  arg(1),
                  arg(2),
                  arg(3),
                  error,
                ) !=
                0) {
              _NativeBindings.fail(error);
            }
            return null;
          case 'stream':
            final callback = NativeCallable<_NativeEmit>.isolateLocal((
              Pointer<Float> samples,
              int length,
            ) {
              final pcm = ByteData(length * 2);
              final values = samples.asTypedList(length);
              for (var i = 0; i < length; i++) {
                final sample = values[i];
                final value = sample.isNaN
                    ? 0
                    : (sample.clamp(-1.0, 1.0) * 32767).truncate();
                pcm.setInt16(i * 2, value, Endian.little);
              }
              reply.send(
                TransferableTypedData.fromList([pcm.buffer.asUint8List()]),
              );
              return 0;
            }, exceptionalReturn: 1);
            try {
              if (_NativeBindings.stream(
                    handle,
                    arg(0),
                    arg(1),
                    arguments[2] as int,
                    callback.nativeFunction,
                    error,
                  ) !=
                  0) {
                _NativeBindings.fail(error);
              }
              return null;
            } finally {
              callback.close();
            }
          default:
            throw StateError('Unknown reader operation: $operation');
        }
      });
      reply.send((result, null));
    } catch (error) {
      reply.send((null, error.toString()));
    }
  });
}
