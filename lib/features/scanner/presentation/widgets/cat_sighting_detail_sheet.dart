import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../domain/entities/cat_sighting.dart';

class CatSightingDetailSheet extends StatefulWidget {
  final CatSighting sighting;
  final String currentUserId;
  final VoidCallback onBoop;
  final VoidCallback? onDirections;

  const CatSightingDetailSheet({
    super.key,
    required this.sighting,
    required this.currentUserId,
    required this.onBoop,
    this.onDirections,
  });

  static Future<void> show({
    required BuildContext context,
    required CatSighting sighting,
    required String currentUserId,
    required VoidCallback onBoop,
    VoidCallback? onDirections,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => CatSightingDetailSheet(
        sighting: sighting,
        currentUserId: currentUserId,
        onBoop: onBoop,
        onDirections: onDirections,
      ),
    );
  }

  @override
  State<CatSightingDetailSheet> createState() => _CatSightingDetailSheetState();
}

class _CatSightingDetailSheetState extends State<CatSightingDetailSheet> {
  late int _boopsCount;
  late bool _hasBooped;

  @override
  void initState() {
    super.initState();
    _boopsCount = widget.sighting.boopsCount;
    _hasBooped = widget.sighting.boopedBy.contains(widget.currentUserId);
  }

  void _handleBoop() {
    if (_hasBooped) return;
    setState(() {
      _boopsCount++;
      _hasBooped = true;
    });
    widget.onBoop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primary,
        content: Text(
          'Booped! +5 community points awarded to ${widget.sighting.authorName}.',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _buildStickerImage(String url) {
    if (url.isEmpty) {
      return const Icon(Icons.pets, color: AppColors.primary, size: 32);
    }
    if (url.startsWith('data:image')) {
      try {
        final commaIdx = url.indexOf(',');
        if (commaIdx != -1) {
          final Uint8List bytes = base64Decode(url.substring(commaIdx + 1));
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) =>
                const Icon(Icons.pets, color: AppColors.primary, size: 32),
          );
        }
      } catch (_) {}
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      errorWidget: (context, url, error) =>
          const Icon(Icons.pets, color: AppColors.primary, size: 32),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: BoxDecoration(
        color: AppColors.dynamicSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(
          top: BorderSide(color: AppColors.dynamicBorder, width: 1.2),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.dynamicBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primary.withAlpha(25),
                      border: Border.all(
                        color: AppColors.dynamicBorder,
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(20),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: _buildStickerImage(widget.sighting.stickerUrl),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.sighting.breed,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.dynamicTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Spotted by ${widget.sighting.authorName} • +${widget.sighting.pawPoints} pts',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.sighting.barangay}, ${widget.sighting.city}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.dynamicTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (widget.sighting.photoUrl.isNotEmpty) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: SizedBox(
                      width: double.infinity,
                      child: _buildStickerImage(widget.sighting.photoUrl),
                    ),
                  ),
                ),
              ],
              if (widget.sighting.quirk.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.dynamicChromeTrack,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.dynamicBorder),
                  ),
                  child: Text(
                    '"${widget.sighting.quirk}"',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontStyle: FontStyle.italic,
                      color: AppColors.dynamicTextSecondary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _hasBooped ? null : _handleBoop,
                      icon: Icon(
                        _hasBooped
                            ? Icons.favorite
                            : Icons.favorite_border_rounded,
                        size: 20,
                      ),
                      label: Text(
                        _hasBooped
                            ? 'Booped ($_boopsCount)'
                            : 'Boop Cat ($_boopsCount)',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                  if (widget.onDirections != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onDirections!.call();
                      },
                      icon: const Icon(Icons.directions_rounded, size: 20),
                      label: const Text(
                        'Directions',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.dynamicTextPrimary,
                        side: BorderSide(
                          color: AppColors.dynamicBorder,
                          width: 1.4,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
