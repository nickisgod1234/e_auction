// ลงขายซ้ำ: เปิดป๊อปอัปและเติมฟอร์มจากข้อมูลสินค้าเก่า · แยกจากหน้าหลักใน L2
part of '../add_auction_page.dart';

extension _RelistLoader on _AddAuctionPageState {
  Future<void> _showRelistDialog() async {
    try {
      // Show loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => Center(
          child: CircularProgressIndicator(),
        ),
      );

      // Load previous auctions
      final previousAuctions = await AddAuctionMethods.getUserPreviousAuctions();
      if (!mounted) return;
      
      // Close loading
      Navigator.of(context).pop();

      if (previousAuctions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('คุณยังไม่มีสินค้าที่เคยลงไปแล้ว'),
            backgroundColor: context.bp.warn,
          ),
        );
        return;
      }

      // Show selection dialog
      showDialog(
        context: context,
        builder: (context) => _RelistAuctionDialog(
          previousAuctions: previousAuctions,
          onSelect: (auction) {
            _loadPreviousAuctionData(auction);
            Navigator.of(context).pop();
          },
        ),
      );
    } catch (e) {
      if (!mounted) return;
      // Close loading if still open
      if (Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('เกิดข้อผิดพลาด: ${AppError.from(e).message}'),
          backgroundColor: context.bp.bad,
        ),
      );
    }
  }

  Future<void> _loadPreviousAuctionData(Map<String, dynamic> auction) async {
    // Set flag to indicate relisting
    _state.isRelistingFromPrevious = true;
    
    // Load ALL data from previous auction EXCEPT dates
    _state.productNameController.text = auction['product_name'] ?? '';
    _state.descriptionController.text = auction['description'] ?? '';
    _state.notesController.text = auction['notes'] ?? '';
    _state.startingPriceController.text = auction['starting_price'] ?? '0';
    _state.minIncrementController.text = auction['min_increment'] ?? '0';
    
    // DO NOT load dates - user must select new dates
    _state.startDate = null;
    _state.endDate = null;

    // Set quotation type
    if (auction['purchase_order_type_id'] != null) {
      _state.updateSelectedQuotationType(
        auction['purchase_order_type_id'],
        auction['quotation_type_name'],
        auction['quotation_type_code'],
      );
    }

    // Set quantity if available
    if (auction['quantity'] != null) {
      _state.quantityController.text = auction['quantity'];
    }

    // Load images from previous auction
    _state.clearSelectedImages();
    final imageUrl = auction['image_url']?.toString() ?? '';
    
    if (imageUrl.isNotEmpty) {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => Center(
          child: CircularProgressIndicator(),
        ),
      );

      try {
        // Parse image URLs
        List<String> imageUrls = AddAuctionMethods.parseImageUrls(imageUrl);
        
        if (imageUrls.isEmpty) {
          // Try to build URL from single image name
          final builtUrl = AddAuctionMethods.buildImageUrl(imageUrl);
          if (builtUrl.isNotEmpty) {
            imageUrls = [builtUrl];
          }
        } else {
          // Build full URLs for each image name
          imageUrls = imageUrls.map((img) {
            final builtUrl = AddAuctionMethods.buildImageUrl(img);
            return builtUrl.isNotEmpty ? builtUrl : img;
          }).where((url) => url.isNotEmpty).toList();
        }

        // Download images (limit to 5 images)
        int downloadedCount = 0;
        for (final url in imageUrls) {
          if (downloadedCount >= 5) break;
          
          final file = await AddAuctionMethods.downloadImageFromUrl(url);
          if (file != null) {
            _state.addSelectedImage(file);
            downloadedCount++;
          }
        }
        if (!mounted) return;

        // Close loading dialog
        if (Navigator.canPop(context)) {
          Navigator.of(context).pop();
        }

        _update(() {});

        // Show success dialog
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.check_circle, color: context.bp.ok, size: 24),
                SizedBox(width: 8),
                Text('โหลดข้อมูลสินค้าเก่าแล้ว'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.bp.okBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.bp.ok.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, size: 16, color: context.bp.ok),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'โหลดข้อมูลสินค้าเก่าทั้งหมดแล้ว (รวมรูปภาพ ${downloadedCount} รูป)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: context.bp.ok,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16),
                Text(
                  'กรุณาเลือก:',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.calendar_today, size: 16, color: context.bp.primary),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'วันที่เริ่มต้นและสิ้นสุด (จำเป็น)',
                        style: TextStyle(
                          fontSize: 14,
                          color: context.bp.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('เข้าใจแล้ว'),
              ),
            ],
          ),
        );
      } catch (e) {
        if (!mounted) return;
        // Close loading dialog if still open
        if (Navigator.canPop(context)) {
          Navigator.of(context).pop();
        }
        
        _update(() {});

        // Show dialog with warning about images
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.info_outline, color: context.bp.primary, size: 24),
                SizedBox(width: 8),
                Text('โหลดข้อมูลสินค้าเก่าแล้ว'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.bp.okBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.bp.ok.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, size: 16, color: context.bp.ok),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'โหลดข้อมูลสินค้าเก่าทั้งหมดแล้ว',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: context.bp.ok,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16),
                Text(
                  'กรุณาเลือก:',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.calendar_today, size: 16, color: context.bp.primary),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'วันที่เริ่มต้นและสิ้นสุด (จำเป็น)',
                        style: TextStyle(
                          fontSize: 14,
                          color: context.bp.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.bp.warnBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 16, color: context.bp.warn),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ไม่สามารถโหลดรูปภาพได้ กรุณาเลือกรูปภาพใหม่',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.bp.warn,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('เข้าใจแล้ว'),
              ),
            ],
          ),
        );
      }
    } else {
      _update(() {});

      // Show dialog without image info
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.info_outline, color: context.bp.primary, size: 24),
              SizedBox(width: 8),
              Text('โหลดข้อมูลสินค้าเก่าแล้ว'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.bp.okBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.bp.ok.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, size: 16, color: context.bp.ok),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'โหลดข้อมูลสินค้าเก่าทั้งหมดแล้ว',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: context.bp.ok,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16),
              Text(
                'กรุณาเลือก:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.calendar_today, size: 16, color: context.bp.primary),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'วันที่เริ่มต้นและสิ้นสุด (จำเป็น)',
                      style: TextStyle(
                        fontSize: 14,
                        color: context.bp.muted,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.bp.warnBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 16, color: context.bp.warn),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'กรุณาเลือกรูปภาพสินค้า',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.bp.warn,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('เข้าใจแล้ว'),
            ),
          ],
        ),
      );
    }
  }
}
