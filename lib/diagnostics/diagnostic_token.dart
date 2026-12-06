import 'dart:convert';

/// Stores a stable message code and its parameters for reports and logs.
String diagnosticToken(String code, List<String> arguments) =>
    'diagnostic.$code${jsonEncode(arguments)}';
