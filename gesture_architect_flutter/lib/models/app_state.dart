import 'package:flutter/material.dart';
import 'geometry.dart';
import 'entities.dart';

enum ActiveTool { select, wall, room, door, window, furniture, staircase, rotate }

enum SelectionKind { wall, opening, furniture, staircase, room }

class SelectedItem {
  final SelectionKind kind;
  final String id;
  const SelectedItem(this.kind, this.id);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SelectedItem &&
          runtimeType == other.runtimeType &&
          kind == other.kind &&
          id == other.id;

  @override
  int get hashCode => Object.hash(kind, id);
}

class ApprovalTransaction {
  final String title;
  final String beforeSnapshot;
  final String afterSnapshot;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const ApprovalTransaction({
    required this.title,
    required this.beforeSnapshot,
    required this.afterSnapshot,
    required this.onAccept,
    required this.onReject,
  });
}

class AppState extends ChangeNotifier {
  ActiveTool _tool = ActiveTool.select;
  String _activeFurniture = 'sofa';
  SelectedItem? _selection;
  bool _snapGrid = true;
  double _gridSize = 0.25; // metres
  bool _ortho = true; // right-angle lock
  bool _axisLock = true;
  bool _askApproval = true;
  ApprovalTransaction? _pendingApproval;
  String _viewMode = '2d'; // '2d', 'split', '3d'
  HouseStyle _houseStyle = HouseStyle.modern;
  int _activeFloor = 0;
  CeilingMode _ceilingMode = CeilingMode.glass;
  bool _isWalkthrough = false;
  final WalkthroughCharacter _character = WalkthroughCharacter(x: 3.0, y: 3.0, z: 0.0);
  MapOverlay? _mapOverlay;
  bool _showAreaSchedule = true;

  // 2-Point Map Calibration state
  bool _isCalibratingMap = false;
  Point2D? _calibA;
  Point2D? _calibB;

  Point2D? _cursorWorld;
  String? _measurementText;
  String _typedLength = '';
  bool _hudCollapsed = false;
  Offset _hudOffset = const Offset(20, 80);

  // Getters
  ActiveTool get tool => _tool;
  String get activeFurniture => _activeFurniture;
  SelectedItem? get selection => _selection;
  bool get snapGrid => _snapGrid;
  double get gridSize => _gridSize;
  bool get ortho => _ortho;
  bool get axisLock => _axisLock;
  bool get askApproval => _askApproval;
  ApprovalTransaction? get pendingApproval => _pendingApproval;
  String get viewMode => _viewMode;
  HouseStyle get houseStyle => _houseStyle;
  HouseStyleTheme get currentTheme => kHouseStyles[_houseStyle]!;
  int get activeFloor => _activeFloor;
  CeilingMode get ceilingMode => _ceilingMode;
  bool get isWalkthrough => _isWalkthrough;
  WalkthroughCharacter get character => _character;
  MapOverlay? get mapOverlay => _mapOverlay;
  bool get showAreaSchedule => _showAreaSchedule;
  bool get isCalibratingMap => _isCalibratingMap;
  Point2D? get calibA => _calibA;
  Point2D? get calibB => _calibB;
  Point2D? get cursorWorld => _cursorWorld;
  String? get measurementText => _measurementText;
  String get typedLength => _typedLength;
  bool get hudCollapsed => _hudCollapsed;
  Offset get hudOffset => _hudOffset;

  void toggleAreaSchedule() {
    _showAreaSchedule = !_showAreaSchedule;
    notifyListeners();
  }

  void startMapCalibration() {
    _isCalibratingMap = true;
    _calibA = null;
    _calibB = null;
    notifyListeners();
  }

  void cancelMapCalibration() {
    _isCalibratingMap = false;
    _calibA = null;
    _calibB = null;
    notifyListeners();
  }

  void setCalibPoint(Point2D pt) {
    if (_calibA == null) {
      _calibA = pt;
    } else {
      _calibB ??= pt;
    }
    notifyListeners();
  }

  void applyMapScale(double knownRealMeters) {
    if (_mapOverlay == null || _calibA == null || _calibB == null || knownRealMeters <= 0.1) return;
    final measuredDist = _calibA!.distanceTo(_calibB!);
    if (measuredDist < 0.05) return;

    final scaleFactor = knownRealMeters / measuredDist;
    final newW = (_mapOverlay!.width * scaleFactor).clamp(2.0, 200.0);
    final newH = (_mapOverlay!.height * scaleFactor).clamp(2.0, 200.0);

    _mapOverlay = _mapOverlay!.copyWith(
      width: newW,
      height: newH,
      calibrationA: _calibA,
      calibrationB: _calibB,
      calibrationDistanceMeters: knownRealMeters,
    );
    _isCalibratingMap = false;
    _calibA = null;
    _calibB = null;
    notifyListeners();
  }

  void setActiveFloor(int floor) {
    if (_activeFloor == floor) return;
    _activeFloor = floor;
    _character.z = floor * 3.0;
    notifyListeners();
  }

  void setCeilingMode(CeilingMode mode) {
    if (_ceilingMode == mode) return;
    _ceilingMode = mode;
    notifyListeners();
  }

  void cycleCeilingMode() {
    const modes = CeilingMode.values;
    final next = (modes.indexOf(_ceilingMode) + 1) % modes.length;
    setCeilingMode(modes[next]);
  }

  void toggleWalkthrough() {
    _isWalkthrough = !_isWalkthrough;
    notifyListeners();
  }

  void setWalkthrough(bool val) {
    if (_isWalkthrough == val) return;
    _isWalkthrough = val;
    notifyListeners();
  }

  void setMapOverlay(MapOverlay? overlay) {
    _mapOverlay = overlay;
    notifyListeners();
  }

  void clearMapOverlay() {
    _mapOverlay = null;
    notifyListeners();
  }

  void setTool(ActiveTool newTool) {
    if (_tool == newTool) return;
    _tool = newTool;
    _selection = null;
    _typedLength = '';
    notifyListeners();
  }

  void cycleTool() {
    const tools = ActiveTool.values;
    final nextIndex = (_tool.index + 1) % tools.length;
    setTool(tools[nextIndex]);
  }

  void setHouseStyle(HouseStyle style) {
    if (_houseStyle == style) return;
    _houseStyle = style;
    notifyListeners();
  }

  void setActiveFurniture(String type) {
    _activeFurniture = type;
    setTool(ActiveTool.furniture);
  }

  void select(SelectedItem? item) {
    if (_selection != item) {
      _selection = item;
      notifyListeners();
    }
  }

  void toggleSnapGrid() {
    _snapGrid = !_snapGrid;
    notifyListeners();
  }

  void setGridSize(double size) {
    _gridSize = size;
    notifyListeners();
  }

  void toggleOrtho() {
    _ortho = !_ortho;
    notifyListeners();
  }

  void toggleAxisLock() {
    _axisLock = !_axisLock;
    notifyListeners();
  }

  void toggleAskApproval() {
    _askApproval = !_askApproval;
    notifyListeners();
  }

  void setViewMode(String mode) {
    _viewMode = mode;
    notifyListeners();
  }

  void setCursor(Point2D? world, [String? measure]) {
    _cursorWorld = world;
    _measurementText = measure;
    notifyListeners();
  }

  void setTypedLength(String typed) {
    _typedLength = typed;
    notifyListeners();
  }

  void toggleHudCollapsed() {
    _hudCollapsed = !_hudCollapsed;
    notifyListeners();
  }

  void setHudOffset(Offset offset) {
    _hudOffset = offset;
    notifyListeners();
  }

  void startApproval(ApprovalTransaction tx) {
    _pendingApproval = tx;
    notifyListeners();
  }

  void resolveApproval(bool accepted) {
    if (_pendingApproval != null) {
      if (accepted) {
        _pendingApproval!.onAccept();
      } else {
        _pendingApproval!.onReject();
      }
      _pendingApproval = null;
      notifyListeners();
    }
  }
}
