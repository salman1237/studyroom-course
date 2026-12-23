import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Fakes every HTTP response through a dio adapter: no test calls a real server.
typedef Reply = ResponseBody Function(RequestOptions request);

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.reply);

  Reply reply;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

Reply json(int status, Object? body, {Map<String, List<String>> headers = const {}}) =>
    (_) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        ...headers,
      },
    );

Reply text(int status, String body, {Map<String, List<String>> headers = const {}}) =>
    (_) => ResponseBody.fromString(body, status, headers: headers);

Reply dioFails(DioExceptionType type) =>
    (request) => throw DioException(requestOptions: request, type: type);
