import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';

/// Bottom sheet đánh giá sản phẩm từ đơn hàng đã hoàn thành (hỗ trợ tiêu đề + tối đa 5 ảnh khi live).
class ReviewOrderSheet extends StatefulWidget {
  const ReviewOrderSheet({super.key, required this.order});

  final Order order;

  @override
  State<ReviewOrderSheet> createState() => _ReviewOrderSheetState();
}

class _ReviewOrderSheetState extends State<ReviewOrderSheet> {
  final _titleCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  final _picker = ImagePicker();
  final List<JavaImage> _images = [];
  int _selectedIndex = 0;
  int _rating = 5;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final remaining = JavaImage.maxReviewImages - _images.length;
    if (remaining <= 0) return;
    try {
      final files = await _picker.pickMultiImage(imageQuality: 85);
      if (files.isEmpty || !mounted) return;
      final loaded = <JavaImage>[];
      for (final file in files.take(remaining)) {
        loaded.add(await JavaImage.fromPicker(file));
      }
      if (!mounted) return;
      setState(() => _images.addAll(loaded));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = dinPetErrorMessage(e));
    }
  }

  Future<void> _submit() async {
    final comment = _commentCtrl.text.trim();
    if (comment.isEmpty) {
      setState(() => _error = 'Vui lòng nhập nhận xét của bạn.');
      return;
    }
    final line = widget.order.lines[_selectedIndex];
    final controller = DinPetScope.read(context);
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (controller.liveMode) {
        await controller.submitJavaReview(
          line.productId,
          _rating,
          _titleCtrl.text.trim(),
          comment,
          images: List.unmodifiable(_images),
        );
      } else {
        DinPetFeatureBridge.instance.addReview(
          productId: line.productId,
          author: controller.customer?.name ?? widget.order.details.name,
          rating: _rating,
          comment: comment,
          variantLabel: dinPetShortVariantLabel(line.product.variantLabel),
          verifiedPurchase: true,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = dinPetErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final selectedLine = widget.order.lines[_selectedIndex];
    final variantText = dinPetShortVariantLabel(selectedLine.product.variantLabel);
    final isLive = DinPetScope.read(context).liveMode;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Đánh giá đơn #${widget.order.code}',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: DinPetPalette.ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Đánh giá sẽ hiển thị nhãn Đã mua tại trang chi tiết sản phẩm.',
              style: TextStyle(fontSize: 12.5, color: DinPetPalette.muted),
            ),
            const SizedBox(height: 14),
            if (widget.order.lines.length > 1) ...[
              const Text(
                'Chọn sản phẩm',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: DinPetPalette.ink,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(widget.order.lines.length, (i) {
                  final line = widget.order.lines[i];
                  final active = i == _selectedIndex;
                  return ChoiceChip(
                    label: Text(line.product.name),
                    selected: active,
                    showCheckmark: false,
                    selectedColor: DinPetPalette.skyTint,
                    backgroundColor: DinPetPalette.softSurface,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? DinPetPalette.primary : DinPetPalette.ink,
                    ),
                    side: BorderSide(
                      color: active ? DinPetPalette.primary : Colors.transparent,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    onSelected: (_) => setState(() => _selectedIndex = i),
                  );
                }),
              ),
              const SizedBox(height: 12),
            ],
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DinPetPalette.softSurface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: DinPetImage(
                      imagePath: selectedLine.product.imageUrl,
                      width: 44,
                      height: 44,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selectedLine.product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: DinPetPalette.ink,
                          ),
                        ),
                        if (variantText != null)
                          Text(
                            'Phân loại: $variantText',
                            style: const TextStyle(
                              fontSize: 12,
                              color: DinPetPalette.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Mức độ hài lòng',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: DinPetPalette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: List.generate(5, (i) {
                final star = i + 1;
                final filled = star <= _rating;
                return IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _rating = star),
                  icon: Icon(
                    filled ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: filled ? DinPetPalette.starGold : DinPetPalette.muted,
                    size: 30,
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _titleCtrl,
              maxLength: 120,
              decoration: dinPetInputDecoration(
                hintText: 'Tiêu đề ngắn (tùy chọn)',
                fillColor: DinPetPalette.softSurface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _commentCtrl,
              minLines: 3,
              maxLines: 5,
              textInputAction: TextInputAction.done,
              decoration: dinPetInputDecoration(
                hintText: 'Chia sẻ cảm nhận thực tế về sản phẩm...',
                fillColor: DinPetPalette.softSurface,
              ),
            ),
            if (isLive) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (var i = 0; i < _images.length; i++)
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            _images[i].bytes,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: GestureDetector(
                            onTap: () => setState(() => _images.removeAt(i)),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (_images.length < JavaImage.maxReviewImages)
                    FilledButton.icon(
                      onPressed: _submitting ? null : _pickImages,
                      icon: const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 18,
                      ),
                      label: Text(
                        'Thêm ảnh (${_images.length}/${JavaImage.maxReviewImages})',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: DinPetPalette.softSurface,
                        foregroundColor: DinPetPalette.ink,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: DinPetPalette.ctaRed,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.ink,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Gửi đánh giá',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
