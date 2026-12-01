/// Which chime to play.
enum CallSoundRole { join, leave }

/// Where a chime comes from. B1 has one variant, [BuiltInChime].
sealed class CallSoundSource {
  const CallSoundSource();
}

/// Synthesised MoonBase chime. [id] is `join` or `leave`.
final class BuiltInChime extends CallSoundSource {
  const BuiltInChime(this.id);

  final String id;

  static const BuiltInChime join = BuiltInChime('join');
  static const BuiltInChime leave = BuiltInChime('leave');

  @override
  bool operator ==(Object other) => other is BuiltInChime && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'BuiltInChime($id)';
}
