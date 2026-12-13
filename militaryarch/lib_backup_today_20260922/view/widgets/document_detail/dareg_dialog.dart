import 'package:flutter/material.dart';
import 'package:get/get.dart';

class StaticDistributionDialog extends StatefulWidget {
  const StaticDistributionDialog({super.key});

  @override
  State<StaticDistributionDialog> createState() =>
      _StaticDistributionDialogState();
}

class _StaticDistributionDialogState extends State<StaticDistributionDialog> {
  // Static list of branches with their selection state
  final List<Map<String, dynamic>> branches = [
    {'name': 'تصدق', 'selected': false},
    {'name': ' يعرض', 'selected': false},
    {'name': 'للعرض اليوم', 'selected': false},
    {'name': 'للعرض باكر', 'selected': false},
    {'name': 'للعرض خلال 48 ساعة', 'selected': false},
    {'name': 'للعرض خلال 72 ساعة', 'selected': false},
    {'name': 'للدراسة والإفادة', 'selected': false},
    {'name': 'لإتخاذ اللازم', 'selected': false},
    {'name': 'للتنسيق والمتابعة', 'selected': false},
    {'name': 'للتنسيق والمتابعة واتخاذ اللازم', 'selected': false},
    {'name': 'هام وعاجل', 'selected': false},
    {'name': 'تراعى درجة السرية فى التداول', 'selected': false},
  ];

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      child: Container(
        width: Get.width * 0.6,
        height: Get.height * 0.6,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'التوزيعات',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
                Row(
                  children: [
                    TextButton.icon(
                      icon: Icon(Icons.select_all, color: Colors.blue.shade700),
                      label: Text('تحديد الكل',
                          style: TextStyle(color: Colors.blue.shade700)),
                      onPressed: () {
                        setState(() {
                          for (var branch in branches) {
                            branch['selected'] = true;
                          }
                        });
                      },
                    ),
                    TextButton.icon(
                      icon: Icon(Icons.deselect, color: Colors.blue.shade700),
                      label: Text('إلغاء تحديد الكل',
                          style: TextStyle(color: Colors.blue.shade700)),
                      onPressed: () {
                        setState(() {
                          for (var branch in branches) {
                            branch['selected'] = false;
                          }
                        });
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: ListView.builder(
                      itemCount: branches.length,
                      itemBuilder: (context, index) {
                        return Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: Colors.grey[300]!),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  branches[index]['name'],
                                  style: const TextStyle(fontSize: 16),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Transform.scale(
                                scale: 1.3,
                                child: Checkbox(
                                  value: branches[index]['selected'],
                                  onChanged: (bool? value) {
                                    setState(() {
                                      branches[index]['selected'] =
                                          value ?? false;
                                    });
                                  },
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(5),
                                    side: const BorderSide(color: Colors.black),
                                  ),
                                  checkColor: Colors.white,
                                  side: const BorderSide(
                                      color: Colors.black87, width: 1),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      border: Border(
                        top: BorderSide(color: Colors.grey[300]!),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'إجمالي العناصر: ${branches.length}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'العناصر المحددة: ${branches.where((item) => item['selected']).length}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                String selectedBranches = branches
                    .where((branch) => branch['selected'])
                    .map((branch) => branch['name'])
                    .join('\n');

                Navigator.pop(context, selectedBranches);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.lightBlue[400],
                minimumSize: Size(Get.width * 0.2, 40),
              ),
              child: const Text(
                'حفظ',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
