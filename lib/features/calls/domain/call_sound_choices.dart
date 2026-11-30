import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_sound.dart';

/// Picks the chime for a join or a leave.
abstract class CallSoundChoices {
  const CallSoundChoices();

  CallSoundSource sourceFor(CallSoundRole role, CallScope? scope);
}

/// B1 choices. [scope] is ignored; every call uses the built-in chime.
class NoBaseCallSoundChoices extends CallSoundChoices {
  const NoBaseCallSoundChoices();

  @override
  CallSoundSource sourceFor(CallSoundRole role, CallScope? scope) {
    return switch (role) {
      CallSoundRole.join => BuiltInChime.join,
      CallSoundRole.leave => BuiltInChime.leave,
    };
  }
}

/// Base-level chime choices.
///
/// The owner-controls feature must expose the session's scope before
/// base-level choices can work. The media session carries the call id
/// only, so B1 passes a null scope and [NoBaseCallSoundChoices] ignores it.
class BaseCallSoundChoices {
  const BaseCallSoundChoices();
}

/// [scope] is null in B1. [choices] decides the source.
CallSoundSource resolveCallSound({
  required CallScope? scope,
  required CallSoundRole role,
  CallSoundChoices choices = const NoBaseCallSoundChoices(),
}) {
  return choices.sourceFor(role, scope);
}
