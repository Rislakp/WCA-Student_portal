import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Reusable Custom Text Field matching the app's design system.
/// Positioned labels, white fill, thin border, prefix & suffix icons, light grey placeholders.
/// When [isPassword] is true, an eye toggle icon is shown on the right to reveal/hide the text.
class CustomTextField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final String hintText;
  final IconData prefixIcon;

  final IconData? trailingIcon;
  final Widget? suffix;
  final VoidCallback? onTrailingTap;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;

  final TextInputType keyboardType;

  final bool isPassword;
  final bool obscureText;
  final bool readOnly;
  final bool enabled;
  final bool isSmallScreen;
  final double borderRadius;
  final Color labelColor;
  final Color textColor;
  final Color focusedBorderColor;

  final String? Function(String?)? validator;

  const CustomTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.hintText,
    required this.prefixIcon,
    this.trailingIcon,
    this.suffix,
    this.onTrailingTap,
    this.onTap,
    this.onChanged,
    this.keyboardType = TextInputType.text,
    this.isPassword = false,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled = true,
    this.isSmallScreen = false,
    this.borderRadius = 8.0,
    this.labelColor = const Color(0xFF334155),
    this.textColor = const Color(0xFF0F172A),
    this.focusedBorderColor = const Color(0xFFBD851E),
    this.validator,
  });

  @override
  State<CustomTextField> createState() => _CustomTextFieldState();
}

class _CustomTextFieldState extends State<CustomTextField> {
  late bool _obscureText;

  @override
  void initState() {
    super.initState();
    // For password fields start obscured; for others use the prop as-is.
    _obscureText = widget.isPassword ? true : widget.obscureText;
  }

  void _toggleVisibility() {
    setState(() {
      _obscureText = !_obscureText;
    });
  }

  @override
  Widget build(BuildContext context) {
    final effectiveBorderRadius = BorderRadius.circular(widget.borderRadius);
    final iconSize = widget.isSmallScreen ? 18.0 : 20.0;
    const iconColor = Color(0xFF94A3B8);

    // Determine the suffix widget:
    //  1. If isPassword → eye/eye-off toggle (always, ignoring trailingIcon/suffix)
    //  2. Else if a custom suffix widget is provided → use it
    //  3. Else if a trailingIcon is provided → tappable icon
    //  4. Otherwise → null
    Widget? suffixWidget;
    if (widget.isPassword) {
      suffixWidget = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _toggleVisibility,
          child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: widget.isSmallScreen ? 10 : 12),
            child: Icon(
              _obscureText
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: iconColor,
              size: iconSize,
            ),
          ),
        ),
      );
    } else if (widget.suffix != null) {
      suffixWidget = widget.suffix;
    } else if (widget.trailingIcon != null) {
      suffixWidget = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTrailingTap ?? widget.onTap,
          child: Icon(
            widget.trailingIcon,
            color: iconColor,
            size: iconSize,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Label above text field
        Text(
          widget.label,
          style: GoogleFonts.inter(
            fontSize: widget.isSmallScreen ? 14 : 15,
            fontWeight: FontWeight.w600,
            color: widget.labelColor,
          ),
        ),

        const SizedBox(height: 6),

        TextFormField(
          controller: widget.controller,
          keyboardType: widget.keyboardType,
          obscureText: widget.isPassword
              ? _obscureText
              : (widget.isPassword && widget.obscureText),
          readOnly: widget.readOnly,
          enabled: widget.enabled,
          onTap: widget.onTap,
          onChanged: widget.onChanged,
          validator: widget.validator,
          style: GoogleFonts.inter(
            fontSize: widget.isSmallScreen ? 15 : 16,
            color: widget.textColor,
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: widget.enabled ? Colors.white : const Color(0xFFF8FAFC),
            hintText: widget.hintText,
            hintStyle: GoogleFonts.inter(
              fontSize: widget.isSmallScreen ? 14 : 15,
              color: const Color(0xFF94A3B8),
            ),
            prefixIcon: Icon(
              widget.prefixIcon,
              color: iconColor,
              size: iconSize,
            ),
            suffixIcon: suffixWidget,
            contentPadding: EdgeInsets.symmetric(
              horizontal: widget.isSmallScreen ? 12 : 14,
              vertical: widget.isSmallScreen ? 12 : 14,
            ),
            border: OutlineInputBorder(
              borderRadius: effectiveBorderRadius,
              borderSide: const BorderSide(
                color: Color(0xFFE2E8F0),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: effectiveBorderRadius,
              borderSide: const BorderSide(
                color: Color(0xFFE2E8F0),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: effectiveBorderRadius,
              borderSide: BorderSide(
                width: 1.5,
                color: widget.focusedBorderColor,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: effectiveBorderRadius,
              borderSide: const BorderSide(
                color: Color(0xFFEF4444),
              ),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: effectiveBorderRadius,
              borderSide: const BorderSide(
                color: Color(0xFFEF4444),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Backward compatibility alias for CustomTextFormField
typedef CustomTextFormField = CustomTextField;
