import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/ai_config_service.dart';

class AiVisionSettingsSheet extends StatefulWidget {
  const AiVisionSettingsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AiVisionSettingsSheet(),
    );
  }

  @override
  State<AiVisionSettingsSheet> createState() => _AiVisionSettingsSheetState();
}

class _AiVisionSettingsSheetState extends State<AiVisionSettingsSheet> {
  final TextEditingController _keyController = TextEditingController();
  bool _obscureText = true;
  bool _isLoading = true;
  bool _isSaving = false;
  String _currentStatus = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentConfig();
  }

  Future<void> _loadCurrentConfig() async {
    final key = await AiConfigService.instance.getApiKey();
    if (mounted) {
      setState(() {
        if (key != null && key.isNotEmpty) {
          _keyController.text = key;
        }
        if (key != null && key.isNotEmpty) {
          _currentStatus =
              'Using your key (${AiConfigService.instance.maskedKey})';
        } else {
          _currentStatus = 'Using the built-in key';
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _saveConfig() async {
    final key = _keyController.text.trim();
    setState(() => _isSaving = true);
    await AiConfigService.instance.setApiKey(key);
    if (!mounted) return;

    setState(() {
      _isSaving = false;
      _currentStatus = key.isNotEmpty
          ? 'Using your key (${AiConfigService.instance.maskedKey})'
          : 'Using the built-in key';
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          key.isNotEmpty
              ? 'Gemini API key saved.'
              : 'Key removed. Using the built-in key.',
        ),
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _clearConfig() async {
    setState(() {
      _keyController.clear();
      _isSaving = true;
    });
    await AiConfigService.instance.clearApiKey();
    await AiConfigService.instance.clearProxyUrl();
    if (!mounted) return;

    setState(() {
      _isSaving = false;
      _currentStatus = 'Using the built-in key';
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Key removed. Using the built-in key.')),
    );
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      decoration: BoxDecoration(
        color: AppColors.dynamicSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: AppColors.dynamicBorder, width: 1.2),
        ),
      ),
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
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(
                  Icons.psychology_outlined,
                  color: AppColors.primary,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Text(
                  'Gemini API Key',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.dynamicTextPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Optional. Add your own Gemini key to check cat photos. It stays on this device.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.dynamicTextSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primary.withAlpha(20),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primary.withAlpha(50)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _currentStatus,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.dynamicTextPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Center(child: CircularProgressIndicator(strokeWidth: 2))
            else ...[
              TextField(
                controller: _keyController,
                obscureText: _obscureText,
                style: TextStyle(color: AppColors.dynamicTextPrimary),
                decoration: InputDecoration(
                  labelText: 'Gemini API Key',
                  labelStyle: TextStyle(color: AppColors.dynamicTextSecondary),
                  hintText: 'AIzaSy...',
                  hintStyle: TextStyle(
                    color: AppColors.dynamicTextSecondary.withAlpha(120),
                  ),
                  filled: true,
                  fillColor: AppColors.dynamicFieldFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppColors.dynamicBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppColors.dynamicBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 2,
                    ),
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureText
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: AppColors.dynamicTextSecondary,
                    ),
                    onPressed: () {
                      setState(() => _obscureText = !_obscureText);
                    },
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isSaving ? null : _clearConfig,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: AppColors.dynamicBorder),
                      foregroundColor: AppColors.dynamicTextSecondary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Remove Key'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _saveConfig,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Save',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                'Get a free key at aistudio.google.com/app/apikey',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.dynamicTextSecondary.withAlpha(160),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
