/// What [joinCall] returns. The domain does not interpret these strings.
class CallTicket {
  const CallTicket({
    required this.callId,
    required this.url,
    required this.token,
  });

  final String callId;
  final String url;
  final String token;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CallTicket &&
        other.callId == callId &&
        other.url == url &&
        other.token == token;
  }

  @override
  int get hashCode => Object.hash(callId, url, token);

  @override
  String toString() => 'CallTicket($callId)';
}
