// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';

class OfficerHeaderTable extends StatelessWidget {
  const OfficerHeaderTable({
    super.key,
    this.officerHeader = true,
    required this.width,
  });
  final bool officerHeader;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10),
      child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
                width: width * 0.04,
                child: const Text(
                  "",
                )),
            if (officerHeader)
              SizedBox(
                  width: width * 0.21,
                  child: const Text(
                    "الاسم",
                  )),
            SizedBox(
                width: officerHeader ? width * 0.25 : width * 0.40,
                child: const Text(
                  "الفرع",
                )),
            SizedBox(
                width: officerHeader ? width * 0.15 : width * 0.20,
                child: const Text(
                  "أساسي / معلومية",
                  textAlign: TextAlign.center,
                )),
            if (officerHeader)
              SizedBox(
                  width: officerHeader ? width * 0.15 : width * 0.25,
                  child: const Text(
                    "تاريخ انتهاء التكليف",
                    textAlign: TextAlign.center,
                  )),
            if (officerHeader)
              SizedBox(
                  width: width * 0.05,
                  child: const Text(
                    "التكليف",
                  )),
          ]),
    );
  }
}
