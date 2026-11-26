import 'dart:async';

import 'compute_off_thread.dart' show OffThreadTask, YieldCallback;

Future<R> computeOffThreadImpl<P, R>(
  OffThreadTask<P, R> task,
  P param,
) async {
  await Future<void>.delayed(Duration.zero);
  return task(param);
}

Future<R> computeChunkedImpl<P, R>({
  required P param,
  required R Function(P param) ioTask,
  required Future<R> Function(P param, YieldCallback maybeYield) webChunkedTask,
  required Duration yieldBudget,
}) async {
  final sw = Stopwatch()..start();
  Future<void> maybeYield() async {
    if (sw.elapsed >= yieldBudget) {
      await Future<void>.delayed(Duration.zero);
      sw.reset();
    }
  }

  return webChunkedTask(param, maybeYield);
}
