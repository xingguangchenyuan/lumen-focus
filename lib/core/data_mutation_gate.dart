import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared write gate without a timer/settings import cycle. Only the backup
/// coordinator updates it; autonomous timer commands must honor it as well as UI.
final dataMutationBlockedProvider = NotifierProvider<DataMutationGate, bool>(
  DataMutationGate.new,
);

class DataMutationGate extends Notifier<bool> {
  @override
  bool build() => false;

  void setBlocked(bool value) => state = value;
}
