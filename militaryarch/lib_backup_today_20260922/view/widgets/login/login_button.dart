import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class LoginButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final Color? color;
  bool isLoading = false; // Assuming you have a loading state
  // Assuming you have a controller

  LoginButton(
      {super.key,
      required this.text,
      required this.onPressed,
      this.color,
      this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    final double height = Get.height;
    // final double width=Get.width;
    return SizedBox(
      width: double.infinity,
      height: height * 0.07,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color ?? const Color(0xFF195A8C),
          padding: EdgeInsets.symmetric(vertical: height * 0.01),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8.0),
          ),
        ),
        child: isLoading
            ? const CircularProgressIndicator(
              color: Colors.white,
            )
            : AutoSizeText(
                text,
                style: const TextStyle(
                    fontSize: 15,
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Cairo'),
                maxLines: 1,
                minFontSize: 5,
              ),
      ),
    );
  }
}
