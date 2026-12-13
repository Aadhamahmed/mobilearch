import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class LoginTextField extends StatefulWidget {
  final String hintText;
  final IconData icon;
  final bool obscureText;
  final bool showToggleVisibilityIcon;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final VoidCallback? onSubmitted;
  final String? label;
  final Color? iconColor;

  const LoginTextField({
    super.key,
    required this.hintText,
    required this.icon,
    this.obscureText = false,
    this.showToggleVisibilityIcon = false,
    required this.controller,
    this.label,
    this.iconColor,
    this.validator,
    this.focusNode,
    this.textInputAction,
    this.onSubmitted,
  });

  @override
  State<LoginTextField> createState() => _LoginTextFieldState();
}

class _LoginTextFieldState extends State<LoginTextField> {
  late bool isObscured;

  @override
  void initState() {
    super.initState();
    isObscured = widget.obscureText;
  }

  @override
  Widget build(BuildContext context) {
    final double height = Get.height;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fieldIconColor = widget.iconColor ??
        (isDark ? Colors.white : AppColor.primaryColor);
    final fieldTextColor = isDark ? Colors.white : AppColor.primaryColor;
    final fillColor =
        isDark ? const Color(0xFF243B4D) : Colors.white;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: SizedBox(
        height: height * 0.07,
        child: TextFormField(
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: fieldTextColor,
          ),
          controller: widget.controller,
          focusNode: widget.focusNode,
          obscureText: isObscured,
          validator: widget.validator,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: (_) => widget.onSubmitted?.call(),
          decoration: InputDecoration(
            prefixIcon: Icon(widget.icon, color: fieldIconColor),
            hintText: widget.hintText,
            label: Text(
              widget.label ?? '',
              style: TextStyle(color: fieldTextColor),
            ),
            hintStyle: TextStyle(
              color: isDark ? Colors.white54 : AppColor.primaryColor,
              fontWeight: FontWeight.bold,
              fontSize: height * 0.018,
            ),
            suffixIcon: widget.showToggleVisibilityIcon && widget.obscureText
                ? IconButton(
                    icon: Icon(
                      isObscured ? Icons.visibility_off : Icons.visibility,
                      color: fieldIconColor,
                    ),
                    onPressed: () {
                      setState(() {
                        isObscured = !isObscured;
                      });
                    },
                  )
                : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide: const BorderSide(color: AppColor.secondaryColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide: const BorderSide(color: AppColor.secondaryColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide: const BorderSide(
                color: AppColor.primaryColor,
                width: 2,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide: const BorderSide(color: Colors.red, width: 2),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide: const BorderSide(color: Colors.red, width: 2),
            ),
            errorStyle: const TextStyle(
              color: Colors.red,
              fontSize: 12,
              height: 0.8,
            ),
            filled: true,
            fillColor: fillColor,
            contentPadding:
                const EdgeInsets.symmetric(vertical: 16.0, horizontal: 12.0),
            isDense: true,
          ),
        ),
      ),
    );
  }
}
