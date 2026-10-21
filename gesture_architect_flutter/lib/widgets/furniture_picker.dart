import 'package:flutter/material.dart';
import '../models/entities.dart';

class FurniturePickerDialog extends StatefulWidget {
  final String currentSelected;
  final ValueChanged<String> onSelected;

  const FurniturePickerDialog({
    super.key,
    required this.currentSelected,
    required this.onSelected,
  });

  @override
  State<FurniturePickerDialog> createState() => _FurniturePickerDialogState();
}

class _FurniturePickerDialogState extends State<FurniturePickerDialog> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<({FurnitureCategory cat, String label, IconData icon})> _tabs = [
    (cat: FurnitureCategory.living, label: 'LIVING', icon: Icons.weekend),
    (cat: FurnitureCategory.bedroom, label: 'BEDROOM', icon: Icons.bed),
    (cat: FurnitureCategory.kitchenDining, label: 'KITCHEN/DINING', icon: Icons.kitchen),
    (cat: FurnitureCategory.bathroom, label: 'BATHROOM', icon: Icons.bathtub),
    (cat: FurnitureCategory.office, label: 'OFFICE', icon: Icons.desk),
    (cat: FurnitureCategory.outdoor, label: 'OUTDOOR', icon: Icons.deck),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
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
        height: 480,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.chair_outlined, color: Color(0xFFFFD400), size: 20),
                const SizedBox(width: 10),
                const Text(
                  'REAL-LIFE ARCHITECTURAL FURNITURE & FIXTURES',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF888E9B), size: 18),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TabBar(
              controller: _tabController,
              isScrollable: true,
              indicatorColor: const Color(0xFFFFD400),
              labelColor: const Color(0xFFFFD400),
              unselectedLabelColor: const Color(0xFF888E9B),
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
              tabs: _tabs.map((t) => Tab(icon: Icon(t.icon, size: 14), text: t.label)).toList(),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: _tabs.map((t) {
                  final items = kFurnitureDefs.values.where((def) => def.category == t.cat).toList();
                  return GridView.builder(
                    itemCount: items.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 2.1,
                    ),
                    itemBuilder: (context, index) {
                      final def = items[index];
                      final isSelected = def.type == widget.currentSelected;

                      return InkWell(
                        onTap: () {
                          widget.onSelected(def.type);
                          Navigator.of(context).pop();
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? const Color(0xFF2A2E37) : const Color(0xFF14161A),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected ? const Color(0xFFFFD400) : const Color(0xFF333740),
                              width: isSelected ? 1.6 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: def.color.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: def.color.withValues(alpha: 0.7)),
                                ),
                                child: Icon(def.icon, size: 18, color: def.color),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      def.label,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${def.width.toStringAsFixed(1)} × ${def.depth.toStringAsFixed(1)} m',
                                      style: const TextStyle(
                                        color: Color(0xFF888E9B),
                                        fontSize: 9.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
