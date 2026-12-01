import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';

/// Override at app root with the platform presenter.
final ringPresenterProvider = Provider<RingPresenter>((ref) {
  throw UnimplementedError('Provide RingPresenter in main.dart');
});
