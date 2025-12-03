import 'package:flutter_test/flutter_test.dart';
import 'package:inflight_request_manager/inflight_request_manager.dart';

void main() {
  group('InFlightRequestManager', () {
    late InFlightRequestManager<String> manager;

    setUp(() {
      manager = InFlightRequestManager<String>();
    });

    test('should execute a simple task and return its result', () async {
      final result = await manager.run('id1', () async {
        return 'result1';
      });

      expect(result, equals('result1'));
    });

    test('should reuse in-flight request with same ID', () async {
      var executionCount = 0;

      final future1 = manager.run('id1', () async {
        executionCount++;
        await Future.delayed(const Duration(milliseconds: 100));
        return 'result1';
      });

      final future2 = manager.run('id1', () async {
        executionCount++;
        return 'result2';
      });

      final results = await Future.wait([future1, future2]);

      expect(results[0], equals('result1'));
      expect(results[1], equals('result1'));
      expect(executionCount, equals(1));
    });

    test('should allow multiple requests with different IDs to run concurrently', () async {
      var task1Started = false;
      var task2Started = false;

      final future1 = manager.run('id1', () async {
        task1Started = true;
        await Future.delayed(const Duration(milliseconds: 50));
        return 'result1';
      });

      final future2 = manager.run('id2', () async {
        task2Started = true;
        await Future.delayed(const Duration(milliseconds: 50));
        return 'result2';
      });

      final results = await Future.wait([future1, future2]);

      expect(results[0], equals('result1'));
      expect(results[1], equals('result2'));
      expect(task1Started, isTrue);
      expect(task2Started, isTrue);
    });

    test('should override existing request when override flag is true', () async {
      var task2Completed = false;

      final future1 = manager.run('id1', () async {
        await Future.delayed(const Duration(milliseconds: 100));
        return 'result1';
      });

      await Future.delayed(const Duration(milliseconds: 10));

      final future2 = manager.run(
        'id1',
        () async {
          await Future.delayed(const Duration(milliseconds: 50));
          task2Completed = true;
          return 'result2';
        },
        override: true,
      );

      final result1 = await future1;
      final result2 = await future2;

      expect(result1, equals('result2'));
      expect(result2, equals('result2'));
      expect(task2Completed, isTrue);
    });

    test('should handle errors and propagate them correctly', () async {
      bool caught = false;
      try {
        await manager.run('id1', () async {
          throw Exception('Test error');
        });
      } catch (e) {
        caught = true;
        expect(e, isA<Exception>());
      }
      expect(caught, isTrue, reason: 'Exception should have been caught');
    });

    test('should allow reusing same ID after request completes', () async {
      final result1 = await manager.run('id1', () async {
        return 'result1';
      });

      expect(result1, equals('result1'));

      final result2 = await manager.run('id1', () async {
        return 'result2';
      });

      expect(result2, equals('result2'));
    });

    test('should handle errors when multiple requests share the same ID', () async {
      final future1 = manager.run('id1', () async {
        await Future.delayed(const Duration(milliseconds: 50));
        throw Exception('Test error');
      });

      final future2 = manager.run('id1', () async {
        return 'result2';
      });

      try {
        await future1;
        fail('future1 should have thrown');
      } catch (e) {
        expect(e, isA<Exception>());
      }

      try {
        await future2;
        fail('future2 should have thrown');
      } catch (e) {
        expect(e, isA<Exception>());
      }
    });

    test('should handle multiple sequential requests correctly', () async {
      final results = <String>[];

      for (var i = 0; i < 5; i++) {
        final result = await manager.run('id$i', () async {
          await Future.delayed(const Duration(milliseconds: 10));
          return 'result$i';
        });
        results.add(result);
      }

      expect(results, equals(['result0', 'result1', 'result2', 'result3', 'result4']));
    });

    test('should handle concurrent requests to different IDs', () async {
      final futures = <Future<String>>[];

      for (var i = 0; i < 10; i++) {
        futures.add(
          manager.run('id$i', () async {
            await Future.delayed(const Duration(milliseconds: 50));
            return 'result$i';
          }),
        );
      }

      final results = await Future.wait(futures);

      expect(results.length, equals(10));
      for (var i = 0; i < 10; i++) {
        expect(results[i], equals('result$i'));
      }
    });

    test('should work with different data types', () async {
      final intManager = InFlightRequestManager<int>();
      final intResult = await intManager.run('id1', () async => 42);
      expect(intResult, equals(42));

      final listManager = InFlightRequestManager<List<String>>();
      final listResult = await listManager.run('id1', () async => ['a', 'b', 'c']);
      expect(listResult, equals(['a', 'b', 'c']));

      final mapManager = InFlightRequestManager<Map<String, dynamic>>();
      final mapResult = await mapManager.run('id1', () async => {'key': 'value'});
      expect(mapResult, equals({'key': 'value'}));

      final nullableManager = InFlightRequestManager<String?>();
      final result = await nullableManager.run('id1', () async => null);
      expect(result, isNull);
    });

    test('should handle rapid successive requests with same ID without override', () async {
      var executionCount = 0;

      final futures = List.generate(5, (_) {
        return manager.run('id1', () async {
          executionCount++;
          await Future.delayed(const Duration(milliseconds: 100));
          return 'result';
        });
      });

      final results = await Future.wait(futures);

      expect(executionCount, equals(1));
      expect(results.every((r) => r == 'result'), isTrue);
    });

    test('should handle override flag with multiple concurrent overrides', () async {
      manager.run('id1', () async {
        await Future.delayed(const Duration(milliseconds: 100));
        return 'result1';
      });

      await Future.delayed(const Duration(milliseconds: 10));

      manager.run(
        'id1',
        () async {
          await Future.delayed(const Duration(milliseconds: 100));
          return 'result2';
        },
        override: true,
      );

      await Future.delayed(const Duration(milliseconds: 10));

      final future3 = manager.run(
        'id1',
        () async {
          await Future.delayed(const Duration(milliseconds: 50));
          return 'result3';
        },
        override: true,
      );

      final result = await future3;
      expect(result, equals('result3'));
    });

    test('should handle errors during override', () async {
      manager.run('id1', () async {
        await Future.delayed(const Duration(milliseconds: 100));
        return 'result1';
      });

      await Future.delayed(const Duration(milliseconds: 10));

      try {
        await manager.run(
          'id1',
          () async {
            throw Exception('Override error');
          },
          override: true,
        );
        fail('Should have thrown an exception');
      } catch (e) {
        expect(e, isA<Exception>());
      }
    });

    test('should allow same ID to be reused after error', () async {
      try {
        await manager.run('id1', () async {
          throw Exception('First error');
        });
        fail('Should have thrown an exception');
      } catch (e) {
        expect(e, isA<Exception>());
      }

      final result = await manager.run('id1', () async {
        return 'success after error';
      });

      expect(result, equals('success after error'));
    });

    test('should handle mixed successful and failed requests', () async {
      final successFuture = manager.run('success', () async {
        await Future.delayed(const Duration(milliseconds: 50));
        return 'success';
      });

      final errorFuture = manager.run('error', () async {
        await Future.delayed(const Duration(milliseconds: 50));
        throw Exception('error');
      });

      final successResult = await successFuture;
      expect(successResult, equals('success'));

      try {
        await errorFuture;
        fail('Should have thrown an exception');
      } catch (e) {
        expect(e, isA<Exception>());
      }
    });
  });
}
