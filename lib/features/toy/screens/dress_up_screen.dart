import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Choose how one camera's channel looks, with a live preview.
///
/// STUB: replaced by the dress-up agent. The constructor is the contract.
class DressUpScreen extends ConsumerStatefulWidget {
  const DressUpScreen({
    super.key,
    required this.cameraId,
    required this.index,
  });

  final String cameraId;

  /// The camera's place in the mix, for `ChannelDress.defaultFor`.
  final int index;

  static Route<void> route({required String cameraId, required int index}) =>
      MaterialPageRoute<void>(
        builder: (_) => DressUpScreen(cameraId: cameraId, index: index),
      );

  @override
  ConsumerState<DressUpScreen> createState() => _DressUpScreenState();
}

class _DressUpScreenState extends ConsumerState<DressUpScreen> {
  @override
  Widget build(BuildContext context) => const Scaffold();
}
