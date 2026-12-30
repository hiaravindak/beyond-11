import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../mock/mock_repositories.dart';
import 'storage_url_service.dart';

/// Displays an image from a direct `http(s)` URL, a local `mock-mem://`
/// reference, or a private Supabase Storage reference (`<bucket>:<path>`)
/// via signed URLs.
class SignedNetworkImage extends ConsumerWidget {
  const SignedNetworkImage({
    super.key,
    required this.imageRef,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.cacheDimension,
  });

  final String imageRef;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;
  final int? cacheDimension;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (imageRef.startsWith('mock-mem://')) {
      final bytes = ref.watch(mockClubStoreProvider).getMockImage(imageRef);
      if (bytes == null) {
        return errorWidget ?? const SizedBox.shrink();
      }
      return Image.memory(
        bytes,
        key: ValueKey(imageRef),
        fit: fit,
        gaplessPlayback: true,
        cacheWidth: cacheDimension,
        errorBuilder: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
      );
    }

    if (imageRef.startsWith('http://') || imageRef.startsWith('https://')) {
      return Image.network(
        imageRef,
        key: ValueKey(imageRef),
        fit: fit,
        gaplessPlayback: true,
        cacheWidth: cacheDimension,
        errorBuilder: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
      );
    }

    final signedAsync = ref.watch(signedStorageUrlProvider(imageRef));
    return signedAsync.when(
      data: (url) {
        if (url == null || url.isEmpty) {
          return errorWidget ?? const SizedBox.shrink();
        }
        return Image.network(
          url,
          key: ValueKey(imageRef),
          fit: fit,
          gaplessPlayback: true,
          cacheWidth: cacheDimension,
          errorBuilder: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
        );
      },
      loading: () => placeholder ?? const SizedBox.shrink(),
      error: (_, _) => errorWidget ?? const SizedBox.shrink(),
    );
  }
}
