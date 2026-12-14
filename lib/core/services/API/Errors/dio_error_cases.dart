import 'package:dio/dio.dart';

import 'error_model.dart';
import 'server_errors.dart';

class DioErrorCases {
  static Never throwDioExceptions(DioException e) {
    final response = e.response;
    final statusCode = response?.statusCode ?? 0;

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        throw ServerErrors(
          errorModel: ErrorModel(
            errorMessage: 'Connection timed out. Please try again.',
            status: statusCode,
          ),
        );
      case DioExceptionType.sendTimeout:
        throw ServerErrors(
          errorModel: ErrorModel(
            errorMessage: 'Request timed out while sending data.',
            status: statusCode,
          ),
        );
      case DioExceptionType.receiveTimeout:
        throw ServerErrors(
          errorModel: ErrorModel(
            errorMessage: 'Server took too long to respond.',
            status: statusCode,
          ),
        );
      case DioExceptionType.badCertificate:
        throw ServerErrors(
          errorModel: ErrorModel(
            errorMessage: 'Invalid SSL certificate.',
            status: statusCode,
          ),
        );
      case DioExceptionType.cancel:
        throw ServerErrors(
          errorModel: ErrorModel(
            errorMessage: 'Request was cancelled.',
            status: statusCode,
          ),
        );
      case DioExceptionType.connectionError:
        throw ServerErrors(
          errorModel: ErrorModel(
            errorMessage: 'No internet connection or network error.',
            status: statusCode,
          ),
        );
      case DioExceptionType.unknown:
        throw ServerErrors(
          errorModel: _buildErrorModel(
            response,
            fallbackMessage: e.message ?? 'An unexpected network error occurred.',
          ),
        );
      case DioExceptionType.badResponse:
        throw ServerErrors(
          errorModel: _buildErrorModel(
            response,
            fallbackMessage:
                response?.statusMessage ?? 'Request failed with status $statusCode.',
          ),
        );
    }
  }

  static ErrorModel _buildErrorModel(
    Response<dynamic>? response, {
    required String fallbackMessage,
  }) {
    final data = response?.data;
    if (data is Map<String, dynamic>) {
      return ErrorModel.fromJson(data);
    }
    return ErrorModel(
      errorMessage: data is String && data.isNotEmpty ? data : fallbackMessage,
      status: response?.statusCode ?? 0,
    );
  }
}
