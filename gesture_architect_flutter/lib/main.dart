import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/architectural_model.dart';
import 'models/app_state.dart';
import 'models/history.dart';
import 'services/gesture_client.dart';
import 'widgets/top_bar.dart';
import 'widgets/tool_bar.dart';
import 'widgets/action_bar.dart';
import 'widgets/approval_banner.dart';
import 'widgets/hand_hud.dart';
import 'widgets/furniture_picker.dart';
import 'widgets/settings_dialog.dart';
import 'widgets/building_map_dialog.dart';
import 'widgets/style_picker_dialog.dart';
import 'widgets/viewport_canvas.dart';
import 'widgets/building_3d_view.dart';
import 'widgets/area_schedule_hud.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GestureArchitectApp());
}

class GestureArchitectApp extends StatelessWidget {
  const GestureArchitectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gesture Architect',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF14161A),
        fontFamily: 'Segoe UI',
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFFD400),
          secondary: Color(0xFF0047FF),
          surface: Color(0xFF1E2024),
        ),
      ),
      home: const ArchitectHomeScreen(),
    );
  }
}

class ArchitectHomeScreen extends StatefulWidget {
  const ArchitectHomeScreen({super.key});

  @override
  State<ArchitectHomeScreen> createState() => _ArchitectHomeScreenState();
}

class _ArchitectHomeScreenState extends State<ArchitectHomeScreen> {
  late ArchitecturalModel _model;
  late AppState _state;
  late HistoryManager _history;
  late GestureClient _gestureClient;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _model = ArchitecturalModel();
    _state = AppState();
    _history = HistoryManager(_model);
    _gestureClient = GestureClient();

    _model.addListener(_onModelChange);
    _state.addListener(_onStateChange);
    _gestureClient.addListener(_onClientChange);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _model.loadSample();
      _notify('Welcome to Gesture Architect (Flutter)');
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _model.removeListener(_onModelChange);
    _state.removeListener(_onStateChange);
    _gestureClient.removeListener(_onClientChange);
    _gestureClient.dispose();
    _model.dispose();
    _state.dispose();
    _history.dispose();
    super.dispose();
  }

  void _onModelChange() => setState(() {});
  void _onStateChange() => setState(() {});
  void _onClientChange() => setState(() {});

  void _notify(String message, [bool isError = false]) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(
            color: isError ? Colors.white : Colors.black,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        backgroundColor: isError ? const Color(0xFFFF3C00) : const Color(0xFFFFD400),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 20, left: 100, right: 100),
      ),
    );
  }

  void _onKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;

    final key = event.logicalKey;
    final isControl = HardwareKeyboard.instance.isControlPressed;

    if (key == LogicalKeyboardKey.keyV) {
      _state.setTool(ActiveTool.select);
      _notify('Tool: SELECT');
    } else if (key == LogicalKeyboardKey.keyW) {
      _state.setTool(ActiveTool.wall);
      _notify('Tool: WALL');
    } else if (key == LogicalKeyboardKey.keyQ) {
      _state.setTool(ActiveTool.room);
      _notify('Tool: ROOM');
    } else if (key == LogicalKeyboardKey.keyD) {
      _state.setTool(ActiveTool.door);
      _notify('Tool: DOOR');
    } else if (key == LogicalKeyboardKey.keyN) {
      _state.setTool(ActiveTool.window);
      _notify('Tool: WINDOW');
    } else if (key == LogicalKeyboardKey.keyU) {
      _state.setTool(ActiveTool.furniture);
      _openFurniturePicker();
    } else if (key == LogicalKeyboardKey.keyR) {
      _state.setTool(ActiveTool.rotate);
      _notify('Tool: ROTATE');
    } else if (key == LogicalKeyboardKey.keyH) {
      _state.toggleHudCollapsed();
    } else if (key == LogicalKeyboardKey.delete || key == LogicalKeyboardKey.backspace) {
      _deleteSelection();
    } else if (isControl && key == LogicalKeyboardKey.keyZ) {
      if (_history.undo()) _notify('Undo');
    } else if (isControl && key == LogicalKeyboardKey.keyY) {
      if (_history.redo()) _notify('Redo');
    } else if (isControl && key == LogicalKeyboardKey.keyS) {
      _exportJson();
    }
  }

  void _deleteSelection() {
    final sel = _state.selection;
    if (sel != null) {
      _history.record('Delete item', () {
        if (sel.kind == SelectionKind.wall) _model.removeWall(sel.id);
        if (sel.kind == SelectionKind.opening) _model.removeOpening(sel.id);
        if (sel.kind == SelectionKind.furniture) _model.removeFurniture(sel.id);
        _state.select(null);
        _notify('Deleted item');
      });
    }
  }

  void _openBuildingMap() {
    showDialog(
      context: context,
      builder: (_) => BuildingMapDialog(
        model: _model,
        state: _state,
        onGenerated: (msg) {
          _notify(msg);
          setState(() {});
        },
      ),
    );
  }

  void _openStylePicker() {
    showDialog(
      context: context,
      builder: (_) => StylePickerDialog(
        state: _state,
        onStyleSelected: (style) {
          _state.setHouseStyle(style);
          _notify('Applied ${_state.currentTheme.label} style');
        },
      ),
    );
  }

  void _openFurniturePicker() {
    showDialog(
      context: context,
      builder: (_) => FurniturePickerDialog(
        currentSelected: _state.activeFurniture,
        onSelected: (type) {
          _state.setActiveFurniture(type);
          _notify('Selected furniture: ${type.toUpperCase()}');
        },
      ),
    );
  }

  void _openSettings() {
    showDialog(
      context: context,
      builder: (_) => SettingsDialog(
        state: _state,
        model: _model,
        gestureClient: _gestureClient,
      ),
    );
  }

  void _exportJson() {
    final map = _model.toMap();
    final jsonStr = const JsonEncoder.withIndent('  ').convert(map);
    Clipboard.setData(ClipboardData(text: jsonStr));
    _notify('Model JSON copied to clipboard');
  }

  void _importJson() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2024),
        title: const Text('Load Model JSON', style: TextStyle(color: Colors.white, fontSize: 14)),
        content: TextField(
          controller: controller,
          maxLines: 8,
          style: const TextStyle(color: Colors.white, fontSize: 11, fontFamily: 'monospace'),
          decoration: InputDecoration(
            hintText: 'Paste Gesture Architect JSON here...',
            hintStyle: const TextStyle(color: Color(0xFF555964), fontSize: 11),
            filled: true,
            fillColor: const Color(0xFF14161A),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD400),
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              try {
                final map = jsonDecode(controller.text) as Map<String, dynamic>;
                _history.record('Load JSON', () {
                  _model.loadFromMap(map);
                });
                Navigator.of(ctx).pop();
                _notify('Model loaded successfully');
              } catch (e) {
                _notify('Failed to parse model JSON: $e', true);
              }
            },
            child: const Text('LOAD'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: Scaffold(
        body: Column(
          children: [
            // Top Bar
            TopBar(
              model: _model,
              state: _state,
              history: _history,
              gestureClient: _gestureClient,
              onNew: () {
                _history.record('New empty model', () => _model.clear());
                _notify('New empty plan');
              },
              onSample: () {
                _history.record('Sample model', () => _model.loadSample());
                _notify('Loaded sample plan');
              },
              onOpenBuildingMap: _openBuildingMap,
              onOpenStylePicker: _openStylePicker,
              onExport: _exportJson,
              onImport: _importJson,
            ),

            // Approval Banner (if previewing change)
            if (_state.pendingApproval != null)
              ApprovalBanner(
                state: _state,
                onAccept: () {
                  _state.resolveApproval(true);
                  _notify('Change accepted');
                },
                onReject: () {
                  _state.resolveApproval(false);
                  _notify('Change rejected');
                },
              ),

            // Main Editor Workspace
            Expanded(
              child: Row(
                children: [
                  // Left Toolbar
                  ToolBar(
                    state: _state,
                    onDelete: _deleteSelection,
                    onFit: () => _notify('Fit view'),
                    onOpenFurniturePicker: _openFurniturePicker,
                  ),

                  // Center Drawing Workspace
                  Expanded(
                    child: Stack(
                      children: [
                        // Viewport layout (2D only or 2D+3D split)
                        if (_state.viewMode == '2d')
                          ViewportCanvas(
                            model: _model,
                            state: _state,
                            history: _history,
                            gestureClient: _gestureClient,
                            onNotify: _notify,
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                flex: 6,
                                child: ViewportCanvas(
                                  model: _model,
                                  state: _state,
                                  history: _history,
                                  gestureClient: _gestureClient,
                                  onNotify: _notify,
                                ),
                              ),
                              Container(width: 1.5, color: const Color(0xFF2C2F36)),
                              Expanded(
                                flex: 4,
                                child: Building3DView(
                                  model: _model,
                                  state: _state,
                                  gestureClient: _gestureClient,
                                ),
                              ),
                            ],
                          ),

                        // Action Bar (Selection controls)
                        Positioned(
                          top: 10,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: ActionBar(
                              model: _model,
                              state: _state,
                              history: _history,
                              onNotify: _notify,
                            ),
                          ),
                        ),

                        // Floating Hand HUD
                        HandHud(
                          state: _state,
                          gestureClient: _gestureClient,
                          onOpenSettings: _openSettings,
                        ),

                        // Real-Time Area Schedule HUD
                        AreaScheduleHud(
                          model: _model,
                          state: _state,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
