/// Clock anchors of the module's boots (ADR 0003): epoch_ms = uptime_ms +
/// offset. The offset of the current boot is measured when DeviceInfo is
/// read: the midpoint of the read minus the uptime it reported.
class ClockAnchors {
  final Map<(int, int), int> _offsets = {};

  /// Keeps the first measurement of a boot: the backend does the same, so a
  /// later, noisier read never moves times already stored.
  void measure({
    required int seqEpoch,
    required int bootId,
    required int uptimeMs,
    required int readStartMs,
    required int readEndMs,
  }) {
    _offsets.putIfAbsent((seqEpoch, bootId), () => (readStartMs + readEndMs) ~/ 2 - uptimeMs);
  }

  int? offset(int seqEpoch, int bootId) => _offsets[(seqEpoch, bootId)];
}
