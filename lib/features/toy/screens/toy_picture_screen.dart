import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One camera's picture over the whole screen, beside its own fader.
///
/// STUB: replaced by the full-screen agent. The constructor is the contract.
class ToyPictureScreen extends ConsumerStatefulWidget {
  const ToyPictureScreen({
    super.key,
    required this.cameraId,
    required this.picture,
  });

  final String cameraId;

  /// Same function as `LiveDeskProps.picture`.
  final Widget? Function(String cameraId) picture;

  static Route<void> route({
    required String cameraId,
    required Widget? Function(String cameraId) picture,
  }) =>
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ToyPictureScreen(cameraId: cameraId, picture: picture),
      );

  @override
  ConsumerState<ToyPictureScreen> createState() => _ToyPictureScreenState();
}

class _ToyPictureScreenState extends ConsumerState<ToyPictureScreen> {
  @override
  Widget build(BuildContext context) => const Scaffold();
}
