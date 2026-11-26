import 'dart:async';

import 'compute_off_thread_stub.dart'
    if (dart.library.io) 'compute_off_thread_io.dart'
    if (dart.library.js_interop) 'compute_off_thread_web.dart' as impl;

typedef OffThreadTask<P, R> = R Function(P param);
typedef YieldCallback = Future<void> Function();

/// Executes a synchronous CPU-bound [task] off the UI thread on IO platforms
/// (`Isolate.run`) or yields cleanly to the event loop on Web/Wasm.
Future<R> computeOffThread<P, R>(OffThreadTask<P, R> task, P param) =>
    impl.computeOffThreadImpl<P, R>(task, param);

/// Runs [ioTask] in `Isolate.run` on `dart:io`, or runs [webChunkedTask] with
/// cooperative [Stopwatch]-budgeted `Future.delayed(Duration.zero)` yields on Web/Wasm.
Future<R> computeChunked<P, R>({
  required P param,
  required R Function(P param) ioTask,
  required Future<R> Function(P param, YieldCallback maybeYield) webChunkedTask,
  Duration yieldBudget = const Duration(milliseconds: 6),
}) =>
    impl.computeChunkedImpl<P, R>(
      param: param,
      ioTask: ioTask,
      webChunkedTask: webChunkedTask,
      yieldBudget: yieldBudget,
    );
