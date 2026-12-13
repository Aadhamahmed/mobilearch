import 'package:flutter/material.dart';

class CustomImage extends StatelessWidget {
  final double w;
  final double h;
  final String path;
  const CustomImage({super.key,required this.h,required this.w,required this.path});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      width: w,
      height: h,
      path,
      fit: BoxFit.contain,
    );
  }
} 