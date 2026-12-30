import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_theme.dart';
import '../common/bb_snackbar.dart';

/// Opens the camera or gallery and returns the chosen photo's path.
/// The system camera and photo picker need no permission of our own.
Future<String?> pickBillPhoto(BuildContext context, ImageSource source) async {
  try {
    final image = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    return image?.path;
  } on PlatformException {
    if (context.mounted) {
      BBSnackbar.showError(
        context,
        source == ImageSource.camera
            ? 'Could not open the camera'
            : 'Could not open your photos',
      );
    }
    return null;
  }
}

/// Shows a bill's photos and lets the user add or remove them.
class PhotoPickerField extends StatelessWidget {
  static const maxPhotos = 5;

  /// Photos already uploaded.
  final List<String> urls;

  /// Photos on this phone, waiting to be uploaded.
  final List<String> paths;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemoveUrl;
  final ValueChanged<String> onRemovePath;

  const PhotoPickerField({
    super.key,
    required this.urls,
    required this.paths,
    required this.onAdd,
    required this.onRemoveUrl,
    required this.onRemovePath,
  });

  Future<void> _add(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return;
    final path = await pickBillPhoto(context, source);
    if (path != null) onAdd(path);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Bill Photos', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final url in urls)
              _thumbnail(BillPhoto(url: url), () => onRemoveUrl(url)),
            for (final path in paths)
              _thumbnail(
                Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.broken_image_outlined),
                ),
                () => onRemovePath(path),
              ),
            if (urls.length + paths.length < maxPhotos)
              InkWell(
                onTap: () => _add(context),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Icon(
                    Icons.add_a_photo_outlined,
                    color: AppColors.primary,
                    semanticLabel: 'Add photo',
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _thumbnail(Widget image, VoidCallback onRemove) {
    return SizedBox(
      width: 80,
      height: 80,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: image),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              tooltip: 'Remove photo',
              onPressed: onRemove,
              iconSize: 16,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

/// An uploaded bill photo, with loading and offline states.
class BillPhoto extends StatelessWidget {
  final String url;
  final BoxFit fit;

  const BillPhoto({super.key, required this.url, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: fit,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      errorBuilder: (_, __, ___) => const Center(
        child: Icon(
          Icons.broken_image_outlined,
          semanticLabel: 'Photo could not be loaded',
        ),
      ),
    );
  }
}
