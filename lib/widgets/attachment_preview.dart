// Faz 2 – Ortak görsel/PDF önizleme, tam ekran yakınlaştırma ve harici açma bileşenleri
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'confirm_dialog.dart';

bool isLikelyPdf(String urlOrName) {
  final raw = urlOrName.trim();
  if (raw.isEmpty) return false;
  final uri = Uri.tryParse(raw);
  final path = (uri != null && uri.path.isNotEmpty) ? uri.path : raw;
  String decoded = path;
  try {
    decoded = Uri.decodeComponent(path);
  } catch (_) {
    // Decode edilemezse ham yol üzerinden kontrol et.
  }
  return decoded.toLowerCase().endsWith('.pdf');
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1)} MB';
}

Future<void> openAttachmentExternally(
  BuildContext context,
  String url,
) async {
  final trimmed = url.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme) {
    await Clipboard.setData(ClipboardData(text: trimmed));
    if (context.mounted) {
      showMessage(
        context,
        'Bağlantı geçersiz; panoya kopyalandı.',
        isError: true,
      );
    }
    return;
  }

  try {
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      await Clipboard.setData(ClipboardData(text: trimmed));
      if (context.mounted) {
        showMessage(
          context,
          'Dosya dışarıda açılamadı; bağlantı panoya kopyalandı.',
          isError: true,
        );
      }
    }
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: trimmed));
    if (context.mounted) {
      showMessage(
        context,
        'Dosya açılamadı; bağlantı panoya kopyalandı.',
        isError: true,
      );
    }
  }
}

void showFullscreenImageViewer(
  BuildContext context, {
  String? imageUrl,
  Uint8List? bytes,
  String title = 'Görsel Önizleme',
}) {
  final url = imageUrl?.trim();
  final data = bytes;
  if ((url == null || url.isEmpty) && data == null) return;

  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (ctx) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(title),
          actions: [
            if (url != null && url.isNotEmpty)
              IconButton(
                tooltip: 'Dışarıda Aç',
                icon: const Icon(Icons.open_in_new),
                onPressed: () => openAttachmentExternally(ctx, url),
              ),
          ],
        ),
        body: InteractiveViewer(
          minScale: 0.8,
          maxScale: 4.0,
          child: Center(
            child: data != null
                ? Image.memory(
                    data,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const _BrokenImagePlaceholder(
                      darkBackground: true,
                    ),
                  )
                : Image.network(
                    url!,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      final expected = loadingProgress.expectedTotalBytes;
                      final loaded = loadingProgress.cumulativeBytesLoaded;
                      return CircularProgressIndicator(
                        color: Colors.white,
                        value: expected != null && expected > 0
                            ? loaded / expected
                            : null,
                      );
                    },
                    errorBuilder: (_, _, _) => _BrokenImagePlaceholder(
                      darkBackground: true,
                      onOpenExternal: () => openAttachmentExternally(ctx, url),
                    ),
                  ),
          ),
        ),
      ),
    ),
  );
}

class AttachmentPreviewCard extends StatelessWidget {
  final String? url;
  final Uint8List? bytes;
  final String? fileName;
  final int? fileSizeBytes;
  final bool? forcePdf;
  final double height;
  final String title;
  final VoidCallback? onRemove;

  const AttachmentPreviewCard({
    super.key,
    this.url,
    this.bytes,
    this.fileName,
    this.fileSizeBytes,
    this.forcePdf,
    this.height = 160,
    this.title = 'Ek Dosya',
    this.onRemove,
  });

  bool get _isPdf {
    if (forcePdf != null) return forcePdf!;
    if (fileName != null && isLikelyPdf(fileName!)) return true;
    if (url != null && isLikelyPdf(url!)) return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final cleanUrl = url?.trim();
    final hasRemote = cleanUrl != null && cleanUrl.isNotEmpty;
    final hasLocal = bytes != null;

    if (!hasRemote && !hasLocal) {
      return const SizedBox.shrink();
    }

    if (_isPdf) {
      final subtitleParts = <String>[
        'PDF Belgesi',
        if (fileSizeBytes != null) formatFileSize(fileSizeBytes!),
      ];
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(
              Icons.picture_as_pdf_outlined,
              size: 32,
              color: colorScheme.error,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (fileName != null && fileName!.trim().isNotEmpty)
                        ? fileName!.trim()
                        : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' • '),
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (hasRemote)
              TextButton.icon(
                onPressed: () => openAttachmentExternally(context, cleanUrl),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Aç'),
              ),
            if (onRemove != null)
              IconButton(
                tooltip: 'Kaldır',
                icon: const Icon(Icons.close),
                onPressed: onRemove,
              ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showFullscreenImageViewer(
              context,
              imageUrl: hasRemote ? cleanUrl : null,
              bytes: bytes,
              title: title,
            ),
            child: Container(
              height: height,
              width: double.infinity,
              color: colorScheme.surfaceContainerHighest,
              child: hasLocal
                  ? Image.memory(
                      bytes!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const _BrokenImagePlaceholder(),
                    )
                  : Image.network(
                      cleanUrl!,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        final expected = loadingProgress.expectedTotalBytes;
                        final loaded = loadingProgress.cumulativeBytesLoaded;
                        return Center(
                          child: CircularProgressIndicator(
                            value: expected != null && expected > 0
                                ? loaded / expected
                                : null,
                          ),
                        );
                      },
                      errorBuilder: (_, _, _) => _BrokenImagePlaceholder(
                        onOpenExternal: () =>
                            openAttachmentExternally(context, cleanUrl),
                      ),
                    ),
            ),
          ),
        ),
        Positioned(
          left: 8,
          bottom: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.zoom_in_rounded,
                  size: 14,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
                Text(
                  fileSizeBytes != null
                      ? 'Büyüt • ${formatFileSize(fileSizeBytes!)}'
                      : 'Büyütmek için dokunun',
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
        if (onRemove != null)
          Positioned(
            right: 8,
            top: 8,
            child: Material(
              color: Colors.black.withValues(alpha: 0.65),
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'Kaldır',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, color: Colors.white, size: 18),
                onPressed: onRemove,
              ),
            ),
          ),
      ],
    );
  }
}

class _BrokenImagePlaceholder extends StatelessWidget {
  final bool darkBackground;
  final VoidCallback? onOpenExternal;

  const _BrokenImagePlaceholder({
    this.darkBackground = false,
    this.onOpenExternal,
  });

  @override
  Widget build(BuildContext context) {
    final color = darkBackground
        ? Colors.white70
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined, size: 32, color: color),
            const SizedBox(height: 6),
            Text(
              'Önizleme yüklenemedi',
              style: TextStyle(color: color, fontSize: 12),
              textAlign: TextAlign.center,
            ),
            if (onOpenExternal != null) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: onOpenExternal,
                icon: Icon(Icons.open_in_new, size: 16, color: color),
                label: Text('Dışarıda Aç', style: TextStyle(color: color)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}