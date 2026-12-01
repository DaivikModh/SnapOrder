import 'package:flutter/material.dart';
import '../constants/api_constants.dart';

/// Shows a circular avatar:
/// - If [imageUrl] is non-null and non-empty, loads it as a NetworkImage with loading & error fallback.
/// - On image error or when no URL is given, shows initials derived from [name].
/// - Initials: first letter of first word + first letter of second word (uppercased).
///   Falls back to '?' for empty/whitespace names.
class InitialsAvatar extends StatelessWidget {
  final String? name;
  final String? imageUrl;
  final double radius;
  final Color? backgroundColor;
  final Color? textColor;
  final double? fontSize;

  const InitialsAvatar({
    super.key,
    this.name,
    this.imageUrl,
    this.radius = 24,
    this.backgroundColor,
    this.textColor,
    this.fontSize,
  });

  static String _initials(String? n) {
    if (n == null || n.trim().isEmpty) return '?';
    final parts = n.trim().split(RegExp(r'\s+'));
    final first = _firstLetter(parts.first);
    if (parts.length == 1) return first;
    final second = _firstLetter(parts[1]);
    return '$first$second';
  }

  static String _firstLetter(String word) {
    if (word.isEmpty) return '';
    return String.fromCharCode(word.runes.first).toUpperCase();
  }

  String _fullImageUrl() {
    if (imageUrl == null || imageUrl!.isEmpty) return '';
    return ApiConstants.formatImageUrl(imageUrl);
  }

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? const Color(0xFFFF6B2C).withValues(alpha: 0.15);
    final tc = textColor ?? const Color(0xFFFF6B2C);
    final fs = fontSize ?? (radius * 0.65);
    final initials = _initials(name);
    final fullUrl = _fullImageUrl();

    if (fullUrl.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bg,
        child: ClipOval(
          child: Image.network(
            fullUrl,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return _buildInitials(bg, tc, fs, initials, radius);
            },
            errorBuilder: (context, error, stackTrace) => _buildInitials(bg, tc, fs, initials, radius),
          ),
        ),
      );
    }

    return _buildInitials(bg, tc, fs, initials, radius);
  }

  static Widget _buildInitials(Color bg, Color tc, double fs, String text, double radius) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: bg,
      child: Text(
        text,
        style: TextStyle(
          color: tc,
          fontSize: fs,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
