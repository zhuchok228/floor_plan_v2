import 'dart:async';
import 'dart:isolate';

import 'compute_off_thread.dart' show OffThreadTask, YieldCallback;

Future<R> computeOffThreadImpl<P, R>(OffThreadTask<P, R> task, P param) =>
    Isolate.run(() => task(param));

Future<R> computeChunkedImpl<P, R>({
  required P param,
  required R Function(P param) ioTask,
  required Future<R> Function(P param, YieldCallback maybeYield) webChunkedTask,
  required Duration yieldBudget,
}) =>
    Isolate.run(() => ioTask(param));
