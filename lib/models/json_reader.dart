/// Thrown when a level file is missing a field or contains an invalid value.
///
/// The [message] always names the level and the exact field path, for
/// example `Level "level_01": missing required field "goal.x"`.
class LevelFormatException implements Exception {
  const LevelFormatException(this.message);

  final String message;

  @override
  String toString() => 'LevelFormatException: $message';
}

/// Reads typed values out of a decoded JSON map and reports problems with the
/// full field path, so a broken level file produces a readable error.
class JsonReader {
  JsonReader(this._json, {required this.levelId, this.path = ''});

  final Map<String, dynamic> _json;

  /// Level identifier used in error messages.
  final String levelId;

  /// Dotted path of this object inside the level file, e.g. `platforms[2]`.
  final String path;

  String _field(String key) => path.isEmpty ? key : '$path.$key';

  Never fail(String problem) =>
      throw LevelFormatException('Level "$levelId": $problem');

  dynamic _required(String key) {
    if (!_json.containsKey(key) || _json[key] == null) {
      fail('missing required field "${_field(key)}"');
    }
    return _json[key];
  }

  /// Reads a required string.
  String string(String key) {
    final value = _required(key);
    if (value is! String || value.trim().isEmpty) {
      fail('field "${_field(key)}" must be a non-empty string');
    }
    return value;
  }

  /// Reads a required number, optionally enforcing that it is above zero.
  double number(String key, {bool positive = false}) {
    final value = _required(key);
    if (value is! num) fail('field "${_field(key)}" must be a number');
    if (positive && value <= 0) {
      fail('field "${_field(key)}" must be greater than 0');
    }
    return value.toDouble();
  }

  /// Reads a required nested object.
  JsonReader object(String key) {
    final value = _required(key);
    if (value is! Map<String, dynamic>) {
      fail('field "${_field(key)}" must be an object');
    }
    return JsonReader(value, levelId: levelId, path: _field(key));
  }

  /// Reads an optional list of objects; a missing field is an empty list.
  List<JsonReader> optionalList(String key) =>
      _json[key] == null ? const [] : list(key);

  /// Reads a required list of objects.
  List<JsonReader> list(String key) {
    final value = _required(key);
    if (value is! List) fail('field "${_field(key)}" must be a list');
    return [
      for (var i = 0; i < value.length; i++)
        if (value[i] is Map<String, dynamic>)
          JsonReader(
            value[i] as Map<String, dynamic>,
            levelId: levelId,
            path: '${_field(key)}[$i]',
          )
        else
          fail('item "${_field(key)}[$i]" must be an object'),
    ];
  }
}
