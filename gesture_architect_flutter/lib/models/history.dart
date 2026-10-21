import 'package:flutter/foundation.dart';
import 'architectural_model.dart';

class HistoryEntry {
  final String label;
  final String snapshot;
  const HistoryEntry(this.label, this.snapshot);
}

class HistoryManager extends ChangeNotifier {
  final ArchitecturalModel model;
  final int maxDepth;
  final List<HistoryEntry> _past = [];
  final List<HistoryEntry> _future = [];
  String? _transactionSnapshot;
  String? _transactionLabel;

  HistoryManager(this.model, {this.maxDepth = 50});

  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;

  void begin(String label) {
    _transactionLabel = label;
    _transactionSnapshot = model.snapshot();
  }

  void end() {
    if (_transactionSnapshot != null && _transactionLabel != null) {
      final current = model.snapshot();
      if (current != _transactionSnapshot) {
        _past.add(HistoryEntry(_transactionLabel!, _transactionSnapshot!));
        if (_past.length > maxDepth) _past.removeAt(0);
        _future.clear();
        notifyListeners();
      }
    }
    _transactionSnapshot = null;
    _transactionLabel = null;
  }

  void cancel() {
    if (_transactionSnapshot != null) {
      model.restore(_transactionSnapshot!, silent: false);
    }
    _transactionSnapshot = null;
    _transactionLabel = null;
  }

  void record(String label, void Function() action) {
    final before = model.snapshot();
    action();
    final after = model.snapshot();
    if (before != after) {
      _past.add(HistoryEntry(label, before));
      if (_past.length > maxDepth) _past.removeAt(0);
      _future.clear();
      notifyListeners();
    }
  }

  bool undo() {
    if (!canUndo) return false;
    final entry = _past.removeLast();
    _future.add(HistoryEntry(entry.label, model.snapshot()));
    model.restore(entry.snapshot, silent: false);
    notifyListeners();
    return true;
  }

  bool redo() {
    if (!canRedo) return false;
    final entry = _future.removeLast();
    _past.add(HistoryEntry(entry.label, model.snapshot()));
    model.restore(entry.snapshot, silent: false);
    notifyListeners();
    return true;
  }

  void clear() {
    _past.clear();
    _future.clear();
    notifyListeners();
  }
}
