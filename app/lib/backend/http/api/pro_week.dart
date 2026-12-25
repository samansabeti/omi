import 'dart:convert';

import 'package:omi/backend/http/api_result.dart';
import 'package:omi/backend/schema/gen/pro_week_wire.g.dart' as wire;
import 'package:omi/env/env.dart';

/// The account's free Pro week (`backend/routers/pro_week.py`). Reading it never starts one.
class ProWeekApi {
  const ProWeekApi({this.send});

  final ApiSend? send;

  Future<ApiResult<wire.GeneratedProWeekResponse>> read() => _call('GET', '');

  /// Starts the week once. [source] is the screen the reader started it from.
  Future<ApiResult<wire.GeneratedProWeekResponse>> start(String source) =>
      _call('POST', '/start', body: jsonEncode({'source': source}));

  Future<ApiResult<wire.GeneratedProWeekResponse>> _call(String method, String path, {String body = ''}) => executeApi(
        request: ApiRequest(url: '${Env.apiBaseUrl}v1/users/me/pro-week$path', method: method, body: body),
        send: send,
        decode: (body) {
          final row = jsonDecode(body);
          if (row is! Map<String, dynamic>) throw const FormatException('invalid pro week response');
          return wire.GeneratedProWeekResponse.fromJson(row);
        },
      );
}
