import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_stage.dart';

const _me = CallParticipant(
  userId: UserId('alice'),
  displayName: 'Ada',
  isLocal: true,
  isSpeaking: false,
  isMuted: false,
);

const _meCam = CallParticipant(
  userId: UserId('alice'),
  displayName: 'Ada',
  isLocal: true,
  isSpeaking: false,
  isMuted: false,
  isCameraOn: true,
);

const _remote = CallParticipant(
  userId: UserId('bob'),
  displayName: 'Bob',
  isLocal: false,
  isSpeaking: false,
  isMuted: false,
);

const _remoteCam = CallParticipant(
  userId: UserId('bob'),
  displayName: 'Bob',
  isLocal: false,
  isSpeaking: false,
  isMuted: false,
  isCameraOn: true,
);

const _caraCam = CallParticipant(
  userId: UserId('cara'),
  displayName: 'Cara',
  isLocal: false,
  isSpeaking: false,
  isMuted: false,
  isCameraOn: true,
);

const _dan = CallParticipant(
  userId: UserId('dan'),
  displayName: 'Dan',
  isLocal: false,
  isSpeaking: false,
  isMuted: false,
);

void main() {
  test('nobody on camera → staged null', () {
    final layout = resolveCallStage(const [_me, _remote], null);
    expect(layout.staged, isNull);
    expect(layout.video, isEmpty);
    expect(layout.stripVideo, isEmpty);
    expect(layout.audioOnly, [_me, _remote]);
  });

  test('only a remote on camera → that remote', () {
    final layout = resolveCallStage(const [_me, _remoteCam], null);
    expect(layout.staged, _remoteCam);
    expect(layout.stripVideo, isEmpty);
    expect(layout.video, [_remoteCam]);
    expect(layout.audioOnly, [_me]);
  });

  test('only me on camera → me', () {
    final layout = resolveCallStage(const [_meCam, _remote], null);
    expect(layout.staged, _meCam);
    expect(layout.stripVideo, isEmpty);
    expect(layout.video, [_meCam]);
    expect(layout.audioOnly, [_remote]);
  });

  test('both on camera, no selection → the remote; me in stripVideo', () {
    final layout = resolveCallStage(const [_meCam, _remoteCam], null);
    expect(layout.staged, _remoteCam);
    expect(layout.stripVideo, [_meCam]);
    expect(layout.video, [_meCam, _remoteCam]);
    expect(layout.audioOnly, isEmpty);
  });

  test('selection set to me → me staged and the remote in the strip', () {
    final layout = resolveCallStage(
      const [_meCam, _remoteCam],
      const UserId('alice'),
    );
    expect(layout.staged, _meCam);
    expect(layout.stripVideo, [_remoteCam]);
  });

  test(
      "selected participant's camera goes off → first remote with camera "
      '(or me if none)', () {
    final withRemote = resolveCallStage(
      const [_meCam, _remote, _caraCam],
      const UserId('bob'),
    );
    expect(withRemote.staged, _caraCam);
    expect(withRemote.stripVideo, [_meCam]);

    final onlyMe = resolveCallStage(
      const [_meCam, _remote],
      const UserId('bob'),
    );
    expect(onlyMe.staged, _meCam);
  });

  test("selected participant's camera comes back on → they're staged again",
      () {
    final off = resolveCallStage(
      const [_meCam, _remote],
      const UserId('bob'),
    );
    expect(off.staged, _meCam);

    final on = resolveCallStage(
      const [_meCam, _remoteCam],
      const UserId('bob'),
    );
    expect(on.staged, _remoteCam);
    expect(on.stripVideo, [_meCam]);
  });

  test(
      'four participants, two on camera → video order, one staged, one strip, '
      'two audioOnly', () {
    final layout = resolveCallStage(
      const [_meCam, _remote, _caraCam, _dan],
      null,
    );
    expect(layout.video, [_meCam, _caraCam]);
    expect(layout.staged, _caraCam);
    expect(layout.stripVideo, [_meCam]);
    expect(layout.audioOnly, [_remote, _dan]);
  });
}
