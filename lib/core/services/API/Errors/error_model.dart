class ErrorModel {
  final String errorMessage;
  final int status;

  ErrorModel({required this.errorMessage, required this.status});

  factory ErrorModel.fromJson(Map<String, dynamic> json) {
    final dynamic rawMessage =
        json['ErrorMessage'] ?? json['message'] ?? json['data'] ?? json['status'];
    final dynamic rawStatus = json['status'] ?? json['code'];
    return ErrorModel(
      errorMessage: rawMessage?.toString() ?? 'An unexpected error occurred',
      status: rawStatus is int ? rawStatus : 0,
    );
  }
}
