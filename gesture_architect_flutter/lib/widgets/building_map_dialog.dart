import 'package:flutter/material.dart';
import '../models/architectural_model.dart';
import '../models/building_map_generator.dart';
import '../models/app_state.dart';
import '../models/entities.dart';
import '../services/file_saver.dart';

class BuildingMapDialog extends StatefulWidget {
  final ArchitecturalModel model;
  final AppState state;
  final void Function(String message) onGenerated;

  const BuildingMapDialog({
    super.key,
    required this.model,
    required this.state,
    required this.onGenerated,
  });

  @override
  State<BuildingMapDialog> createState() => _BuildingMapDialogState();
}

class _BuildingMapDialogState extends State<BuildingMapDialog> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Custom generator fields
  double _width = 12.0;
  double _depth = 8.0;
  int _bedrooms = 2;
  bool _includeKitchenIsland = true;
  bool _includeBathtub = true;
  bool _includePatio = true;

  // Real Map upload fields
  double _mapRealWidth = 15.0;
  double _mapRealDepth = 10.0;
  int _mapTargetFloor = 0;
  bool _keepOverlayUnderGrid = true;
  final String _selectedScanPreset = 'cadastral_survey';
  String? _uploadedBase64Image;
  String? _uploadedFileName;

  final List<({String id, String title, String subtitle, String dimensions, IconData icon})> _presets = [
    (
      id: 'multi_floor_villa',
      title: '2-Floor Luxury Duplex Villa',
      subtitle: 'Ground floor living, 2-car garage with cars, 1st floor master suite, office & terrace.',
      dimensions: '14.0 × 10.0 m · 2 Floors',
      icon: Icons.layers,
    ),
    (
      id: 'modern_villa',
      title: 'Modern Open-Plan Villa',
      subtitle: 'Living great room, master suite, kitchen island & luxury bath.',
      dimensions: '12.0 × 9.0 m (108 m²)',
      icon: Icons.villa,
    ),
    (
      id: 'brutalist_pavilion',
      title: 'Brutalist Concrete Pavilion',
      subtitle: 'Monolithic raw concrete, central atrium courtyard & executive studio.',
      dimensions: '14.0 × 10.0 m (140 m²)',
      icon: Icons.domain,
    ),
    (
      id: 'cartoon_house',
      title: 'Cartoon Cozy Cottage',
      subtitle: 'Playful cel-shaded rooms, compact fireplace, tub and colorful furniture.',
      dimensions: '10.0 × 8.0 m (80 m²)',
      icon: Icons.cottage,
    ),
    (
      id: 'industrial_loft',
      title: 'Urban Industrial Loft',
      subtitle: 'Exposed brick walls, open kitchen bar and high-ceiling master alcove.',
      dimensions: '13.0 × 7.0 m (91 m²)',
      icon: Icons.apartment,
    ),
    (
      id: 'scandinavian_home',
      title: 'Scandinavian Nordic Home',
      subtitle: 'Airy wooden interiors, spa bathtub, green planters & hygge comfort.',
      dimensions: '11.0 × 8.0 m (88 m²)',
      icon: Icons.home,
    ),
    (
      id: 'compact_studio',
      title: 'Compact Studio Apartment',
      subtitle: 'Efficient studio with partition, kitchenette, and full bathroom.',
      dimensions: '6.0 × 5.0 m (30 m²)',
      icon: Icons.living,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1E2024),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        width: 620,
        height: 520,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFD400),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(Icons.map, color: Colors.black, size: 20),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BUILDING MAP & AUTO-GENERATOR',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        letterSpacing: 1.0,
                      ),
                    ),
                    Text(
                      'Generate architectural floor plans and furniture automatically',
                      style: TextStyle(color: Color(0xFF888E9B), fontSize: 11),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF888E9B), size: 18),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFFFFD400),
              labelColor: const Color(0xFFFFD400),
              unselectedLabelColor: const Color(0xFF888E9B),
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
              tabs: const [
                Tab(icon: Icon(Icons.dashboard_customize, size: 16), text: 'PRESETS'),
                Tab(icon: Icon(Icons.tune, size: 16), text: 'CUSTOM LOT'),
                Tab(icon: Icon(Icons.upload_file, size: 16), text: 'REAL MAP SCAN'),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Presets
                  ListView.separated(
                    itemCount: _presets.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final p = _presets[index];
                      return Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF14161A),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF333740)),
                        ),
                        child: ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2A2E37),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(p.icon, color: const Color(0xFFFFD400), size: 22),
                          ),
                          title: Text(
                            p.title,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          subtitle: Text(
                            '${p.subtitle}\n${p.dimensions}',
                            style: const TextStyle(color: Color(0xFF888E9B), fontSize: 11),
                          ),
                          isThreeLine: true,
                          trailing: ElevatedButton.icon(
                            icon: const Icon(Icons.auto_awesome, size: 14),
                            label: const Text('GENERATE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFD400),
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            onPressed: () {
                              BuildingMapGenerator.generatePreset(widget.model, p.id);
                              widget.onGenerated('Generated ${p.title}');
                              Navigator.of(context).pop();
                            },
                          ),
                        ),
                      );
                    },
                  ),

                  // Tab 2: Custom Generator
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Lot Width: ${_width.toStringAsFixed(1)} m',
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                  Slider(
                                    value: _width,
                                    min: 6.0,
                                    max: 24.0,
                                    divisions: 36,
                                    activeColor: const Color(0xFFFFD400),
                                    onChanged: (val) => setState(() => _width = val),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Lot Depth: ${_depth.toStringAsFixed(1)} m',
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                  Slider(
                                    value: _depth,
                                    min: 5.0,
                                    max: 18.0,
                                    divisions: 26,
                                    activeColor: const Color(0xFFFFD400),
                                    onChanged: (val) => setState(() => _depth = val),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Text(
                              'Number of Bedrooms:',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 16),
                            SegmentedButton<int>(
                              segments: const [
                                ButtonSegment(value: 1, label: Text('1 Bed')),
                                ButtonSegment(value: 2, label: Text('2 Beds')),
                                ButtonSegment(value: 3, label: Text('3 Beds')),
                              ],
                              selected: {_bedrooms},
                              onSelectionChanged: (val) => setState(() => _bedrooms = val.first),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Include Kitchen Island & Bar', style: TextStyle(color: Colors.white, fontSize: 12)),
                          value: _includeKitchenIsland,
                          activeThumbColor: const Color(0xFFFFD400),
                          onChanged: (val) => setState(() => _includeKitchenIsland = val),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Include Luxury Bathtub in Bathroom', style: TextStyle(color: Colors.white, fontSize: 12)),
                          value: _includeBathtub,
                          activeThumbColor: const Color(0xFFFFD400),
                          onChanged: (val) => setState(() => _includeBathtub = val),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Include Outdoor Patio / Terrace Furniture', style: TextStyle(color: Colors.white, fontSize: 12)),
                          value: _includePatio,
                          activeThumbColor: const Color(0xFFFFD400),
                          onChanged: (val) => setState(() => _includePatio = val),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.architecture, size: 18),
                            label: Text(
                              'AUTO-GENERATE BUILDING (${_width.toStringAsFixed(1)} × ${_depth.toStringAsFixed(1)} m · ${(_width * _depth).toStringAsFixed(0)} m²)',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFD400),
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () {
                              BuildingMapGenerator.generateCustom(
                                model: widget.model,
                                width: _width,
                                depth: _depth,
                                bedrooms: _bedrooms,
                                includeKitchenIsland: _includeKitchenIsland,
                                includeBathtub: _includeBathtub,
                                includePatio: _includePatio,
                              );
                              widget.onGenerated('Generated custom ${_width.toStringAsFixed(1)} × ${_depth.toStringAsFixed(1)} m floor plan');
                              Navigator.of(context).pop();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Tab 3: Real Map Upload & Scan
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF14161A),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF333740)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.document_scanner, color: Color(0xFFFFD400), size: 18),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'CALIBRATED ARCHITECTURAL MAP SCAN',
                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text('READY TO VECTORIZE', style: TextStyle(color: Color(0xFF00E5FF), fontSize: 9, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Container(
                                height: 90,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0B1422),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFF193B68)),
                                ),
                                child: Stack(
                                  children: [
                                    Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _uploadedBase64Image != null ? Icons.image : Icons.map_outlined,
                                            color: const Color(0xFF00E5FF).withValues(alpha: 0.8),
                                            size: 32,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _uploadedFileName != null
                                                ? '$_uploadedFileName · Metric Calibrated Scale 1:100'
                                                : '$_selectedScanPreset · Metric Calibration Scale 1:100',
                                            style: const TextStyle(color: Color(0xFF88A8D0), fontSize: 10, fontFamily: 'monospace'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(Icons.file_upload_outlined, size: 16),
                                      label: Text(
                                        _uploadedFileName != null ? 'BLUEPRINT: $_uploadedFileName' : 'CHOOSE LOCAL BLUEPRINT (PNG / JPG)',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF00E5FF),
                                        side: const BorderSide(color: Color(0xFF00E5FF)),
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                      ),
                                      onPressed: () async {
                                        final b64 = await pickImageAsBase64();
                                        if (b64 != null) {
                                          setState(() {
                                            _uploadedBase64Image = b64;
                                            _uploadedFileName = 'Custom Blueprint';
                                          });
                                          widget.onGenerated('Local blueprint loaded into vectorizer pipeline');
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.straighten, size: 16),
                                    label: const Text('2-PT CALIBRATE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFFFFD400),
                                      side: const BorderSide(color: Color(0xFFFFD400)),
                                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                                    ),
                                    onPressed: () {
                                      widget.state.setMapOverlay(
                                        MapOverlay(
                                          base64Image: _uploadedBase64Image,
                                          width: _mapRealWidth,
                                          height: _mapRealDepth,
                                          opacity: 0.45,
                                          visible: true,
                                        ),
                                      );
                                      widget.state.startMapCalibration();
                                      widget.onGenerated('2-Point Calibrator Active: Click Point A, then Point B on canvas.');
                                      Navigator.of(context).pop();
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Real-World Width: ${_mapRealWidth.toStringAsFixed(1)} m',
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                  Slider(
                                    value: _mapRealWidth,
                                    min: 8.0,
                                    max: 30.0,
                                    divisions: 22,
                                    activeColor: const Color(0xFFFFD400),
                                    onChanged: (v) => setState(() => _mapRealWidth = v),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Real-World Depth: ${_mapRealDepth.toStringAsFixed(1)} m',
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                  Slider(
                                    value: _mapRealDepth,
                                    min: 6.0,
                                    max: 24.0,
                                    divisions: 18,
                                    activeColor: const Color(0xFFFFD400),
                                    onChanged: (v) => setState(() => _mapRealDepth = v),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Text('Target Floor:', style: TextStyle(color: Colors.white, fontSize: 12)),
                            const SizedBox(width: 12),
                            ChoiceChip(
                              label: const Text('Ground Floor (0)'),
                              selected: _mapTargetFloor == 0,
                              onSelected: (_) => setState(() => _mapTargetFloor = 0),
                              selectedColor: const Color(0xFFFFD400),
                              labelStyle: TextStyle(
                                color: _mapTargetFloor == 0 ? Colors.black : Colors.white70,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('1st Floor (1)'),
                              selected: _mapTargetFloor == 1,
                              onSelected: (_) => setState(() => _mapTargetFloor = 1),
                              selectedColor: const Color(0xFFFFD400),
                              labelStyle: TextStyle(
                                color: _mapTargetFloor == 1 ? Colors.black : Colors.white70,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Keep Map Blueprint Overlay Visible Under 2D Grid', style: TextStyle(color: Colors.white, fontSize: 12)),
                          value: _keepOverlayUnderGrid,
                          activeThumbColor: const Color(0xFFFFD400),
                          onChanged: (val) => setState(() => _keepOverlayUnderGrid = val),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.bolt, size: 18),
                            label: Text(
                              'AUTO-VECTORIZE CAD PLAN FROM REAL MAP (${_mapRealWidth.toStringAsFixed(1)} × ${_mapRealDepth.toStringAsFixed(1)} m)',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF00E5FF),
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () {
                              BuildingMapGenerator.vectorizeUploadedMap(
                                model: widget.model,
                                width: _mapRealWidth,
                                depth: _mapRealDepth,
                                floor: _mapTargetFloor,
                                mapStyle: _selectedScanPreset,
                              );
                              if (_keepOverlayUnderGrid) {
                                widget.state.setMapOverlay(
                                  MapOverlay(
                                    base64Image: _uploadedBase64Image,
                                    width: _mapRealWidth,
                                    height: _mapRealDepth,
                                    opacity: 0.35,
                                    visible: true,
                                  ),
                                );
                              }
                              widget.onGenerated('Vectorized real architectural map into CAD walls & rooms');
                              Navigator.of(context).pop();
                            },
                          ),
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
