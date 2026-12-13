import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_app/core/services/API/Errors/dio_error_cases.dart';
import 'package:quran_app/core/services/API/Errors/error_model.dart';
import 'package:quran_app/core/services/API/Errors/server_errors.dart';

void main() {
  group('DioErrorCases.throwDioExceptions', () {
    final requestOptions = RequestOptions(path: '/test');

    test('handles connectionError with null response without crashing', () {
      final exception = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.connectionError,
      );

      expect(
        () => DioErrorCases.throwDioExceptions(exception),
        throwsA(
          isA<ServerErrors>()
              .having((e) => e.errorModel.status, 'status', 0)
              .having(
                (e) => e.errorModel.errorMessage,
                'errorMessage',
                isNotEmpty,
              ),
        ),
      );
    });

    test('handles connectionTimeout with null response', () {
      final exception = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.connectionTimeout,
      );

      expect(
        () => DioErrorCases.throwDioExceptions(exception),
        throwsA(isA<ServerErrors>()),
      );
    });

    test('handles alquran.cloud badResponse payload with String status', () {
      final exception = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: requestOptions,
          statusCode: 404,
          data: {
            'code': 404,
            'status': 'NOT FOUND',
            'data': 'Resource not found.',
          },
        ),
      );

      expect(
        () => DioErrorCases.throwDioExceptions(exception),
        throwsA(
          isA<ServerErrors>()
              .having(
                (e) => e.errorModel.errorMessage,
                'errorMessage',
                'Resource not found.',
              )
              .having((e) => e.errorModel.status, 'status', 0),
        ),
      );
    });

    test('handles plain text badResponse body safely', () {
      final exception = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: requestOptions,
          statusCode: 502,
          data: 'Bad Gateway',
        ),
      );

      expect(
        () => DioErrorCases.throwDioExceptions(exception),
        throwsA(
          isA<ServerErrors>()
              .having(
                (e) => e.errorModel.errorMessage,
                'errorMessage',
                'Bad Gateway',
              )
              .having((e) => e.errorModel.status, 'status', 502),
        ),
      );
    });
  });

  group('ErrorModel.fromJson', () {
    test('parses legacy ErrorMessage and int status keys', () {
      final model = ErrorModel.fromJson({
        'ErrorMessage': 'Invalid request',
        'status': 400,
      });

      expect(model.errorMessage, 'Invalid request');
      expect(model.status, 400);
    });
  });
}
