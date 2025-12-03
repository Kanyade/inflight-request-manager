import 'dart:async';

import 'package:async/async.dart';

/// A helper class to manage in-flight requests identified by a unique ID.
/// It ensures that only one request with the same ID is processed at a time,
/// and provides options to override existing requests.
class _InFlightOperation<T> {
  const _InFlightOperation(this.completer, this.currentTask);

  final CancelableCompleter<T> completer;
  final CancelableOperation<void> currentTask;
}

/// Manages in-flight requests to prevent duplicate operations identified by unique IDs.
/// If a request with the same ID is already in progress, it can either return the existing
/// result or override it with a new request based on the `override` flag.
///
/// This is particularly useful in scenarios like network requests where multiple
/// requests for the same resource might be initiated simultaneously.
///
/// Since it is using IDs, you don't necessarily have to use
/// this with only one kind of request but generally that use-case is the more common.
///
/// Example usage:
/// ```dart
/// final manager = InFlightRequestManager<String>();
///
/// Future<String> fetchData(String id) {
///   return manager.run(id, () async {
///     // Simulate a network request or any async operation
///     await Future.delayed(Duration(seconds: 2));
///     return 'Data for $id';
///   });
/// }
/// ```
class InFlightRequestManager<T> {
  final _inFlight = <String, _InFlightOperation<T>>{};

  Future<T> run(String id, Future<T> Function() task, {bool override = false}) async {
    final existingOperation = _inFlight[id];

    if (existingOperation != null && override) {
      await existingOperation.currentTask.cancel();
    } else if (existingOperation != null && !override) {
      return _inFlight[id]!.completer.operation.value;
    }

    final completer = existingOperation?.completer ?? CancelableCompleter<T>();
    var isCanceled = false;

    final taskOperation = CancelableOperation.fromFuture(
      Future.microtask(() async {
        try {
          final result = await task();

          if (!completer.isCompleted && !isCanceled) {
            completer.complete(result);
          }
        } catch (error, stackTrace) {
          if (!completer.isCompleted && !isCanceled) {
            completer.completeError(error, stackTrace);
          }
        }
      }),
      onCancel: () => isCanceled = true,
    );

    _inFlight[id] = _InFlightOperation(completer, taskOperation);

    completer.operation.value.whenComplete(() {
      _inFlight.remove(id);
    }).ignore();

    return completer.operation.value;
  }
}
