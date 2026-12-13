import 'package:flutter/material.dart';

class PaginationWidget extends StatelessWidget {
  final int currentPage;
  final int rowsPerPage;
  final int totalItems;
  final Function(int) onRowsPerPageChanged;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onNextPage;

  const PaginationWidget({
    super.key,
    required this.currentPage,
    required this.rowsPerPage,
    required this.totalItems,
    required this.onRowsPerPageChanged,
    this.onPreviousPage,
    this.onNextPage,
  });

  @override
  Widget build(BuildContext context) {
    final startItem = currentPage * rowsPerPage + 1;
    final endItem = ((currentPage + 1) * rowsPerPage > totalItems)
        ? totalItems
        : (currentPage + 1) * rowsPerPage;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8),
      child: Row(
        children: [          const Text(
            "عدد السجلات بالصفحة:",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 8),
          DropdownButton<int>(
            value: rowsPerPage,
            items: [8, 20, 50]
                .map((e) => DropdownMenuItem(value: e, child: Text("$e")))
                .toList(),
            onChanged: (value) {
              if (value != null) {
                onRowsPerPageChanged(value);
              }
            },
          ),
          const Spacer(),
          Text(
            "$startItem-$endItem من $totalItems",
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          IconButton(
            icon: const Icon(Icons.arrow_back_ios),
            onPressed: onPreviousPage,
          ),
          IconButton(
            icon: const Icon(Icons.arrow_forward_ios),
            onPressed: onNextPage,
          ),
        ],
      ),
    );
  }
}
