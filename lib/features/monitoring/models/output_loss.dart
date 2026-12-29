/// What happens to the sound when headphones, a car or a speaker disconnect.
/// Monitoring itself goes on in both cases.
enum OutputLoss {
  /// The rooms go on playing, now from the phone.
  keepPlaying,

  /// Every room is muted until someone presses play.
  goQuiet,
}

const _outputLossNames = <OutputLoss, String>{
  OutputLoss.keepPlaying: 'keep',
  OutputLoss.goQuiet: 'quiet',
};

String outputLossToName(OutputLoss value) => _outputLossNames[value] ?? 'keep';

/// Tolerant: anything unknown keeps playing. A monitor that turned silent
/// because of a damaged setting would be the worse mistake.
OutputLoss outputLossFromName(Object? raw) {
  for (final entry in _outputLossNames.entries) {
    if (entry.value == raw) return entry.key;
  }
  return OutputLoss.keepPlaying;
}
