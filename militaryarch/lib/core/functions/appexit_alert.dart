import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

Future<bool> alertExitApp() {
  Get.defaultDialog(
      title: "تنبيه",
      titleStyle:
          const TextStyle(fontWeight: FontWeight.w900, color: Colors.white),
      middleTextStyle:
          const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
      middleText: "هل تريد الخروج من التطبيق ؟",
      backgroundColor: AppColor.secondaryColor,
      actions: [
        MaterialButton(
            color: AppColor.secondaryColor,
            onPressed: () {
              exit(0);
            },
            child: const Text(
              "تاكيد الخروج",
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            )),
        MaterialButton(
            color: AppColor.secondaryColor,
            onPressed: () {
              Get.back();
            },
            child: const Text("الغاء",
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold))),
      ]);
  return Future.value(true);
}
