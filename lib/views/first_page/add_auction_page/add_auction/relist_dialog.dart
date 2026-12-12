// ป๊อปอัปเลือกสินค้าเก่ามาลงขายซ้ำ · แยกจากหน้าหลักใน L2
part of '../add_auction_page.dart';

class _RelistAuctionDialog extends StatelessWidget {
  final List<Map<String, dynamic>> previousAuctions;
  final Function(Map<String, dynamic>) onSelect;

  const _RelistAuctionDialog({
    required this.previousAuctions,
    required this.onSelect,
  });

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    try {
      final date = DateTime.parse(dateStr);
      return DateFormat('dd/MM/yyyy').format(date);
    } catch (e) {
      return dateStr;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        width: double.maxFinite,
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.bp.header,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.repeat, color: context.bp.onHeader, size: 24),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'เลือกสินค้าเก่ามาลงซ้ำ',
                      style: TextStyle(
                        color: context.bp.onHeader,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: context.bp.onHeader),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            // Content
            Flexible(
              child: previousAuctions.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.inbox, size: 64, color: context.bp.faint),
                          SizedBox(height: 16),
                          Text(
                            'ไม่มีสินค้าเก่า',
                            style: TextStyle(
                              fontSize: 16,
                              color: context.bp.muted,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: previousAuctions.length,
                      padding: EdgeInsets.all(8),
                      itemBuilder: (context, index) {
                        final auction = previousAuctions[index];
                        
                        // Build image URL from image data
                        String? displayImageUrl;
                        final imageData = auction['image_url']?.toString() ?? '';
                        if (imageData.isNotEmpty) {
                          final imageUrls = AddAuctionMethods.parseImageUrls(imageData);
                          if (imageUrls.isNotEmpty) {
                            displayImageUrl = AddAuctionMethods.buildImageUrl(imageUrls.first);
                          } else {
                            displayImageUrl = AddAuctionMethods.buildImageUrl(imageData);
                          }
                        }
                        
                        return Card(
                          margin: EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: InkWell(
                            onTap: () => onSelect(auction),
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  // Image or placeholder
                                  Container(
                                    width: 60,
                                    height: 60,
                                    decoration: BoxDecoration(
                                      color: context.bp.surfaceAlt,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: displayImageUrl != null && displayImageUrl.isNotEmpty
                                        ? ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: CachedNetworkImage(

                                              imageUrl: displayImageUrl,
                                              memCacheWidth: imageCacheWidth(),
                                              fit: BoxFit.cover,
                                              placeholder: (context, url) => Center(
                                                child: SizedBox(
                                                  width: 24,
                                                  height: 24,
                                                  child: CircularProgressIndicator(strokeWidth: 2),
                                                ),
                                              ),
                                              errorWidget: (context, url, error) => Icon(Icons.image, color: context.bp.faint),
                                              fadeInDuration: const Duration(milliseconds: 200),
                                            ),
                                          )
                                        : Icon(Icons.image, color: context.bp.faint),
                                  ),
                                  SizedBox(width: 12),
                                  // Details
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          auction['product_name'] ?? 'ไม่มีชื่อสินค้า',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Icon(Icons.attach_money, size: 14, color: context.bp.muted),
                                            SizedBox(width: 4),
                                            Text(
                                              Format.formatCurrency(
                                                double.tryParse(auction['starting_price'] ?? '0') ?? 0,
                                              ),
                                              style: TextStyle(
                                                fontSize: 14,
                                                color: context.bp.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                        SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Icon(Icons.calendar_today, size: 14, color: context.bp.muted),
                                            SizedBox(width: 4),
                                            Text(
                                              'สิ้นสุด: ${_formatDate(auction['end_date'])}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: context.bp.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.chevron_right, color: context.bp.faint),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            // Footer
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.bp.bg,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('ยกเลิก'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
