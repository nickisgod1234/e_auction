// หน้าจัดการผู้ชนะ: การ์ดผู้ชนะและการ์ดประมูลที่รอประกาศ · แยกจากหน้าหลักใน L2
part of '../winner_management_page.dart';

extension _Cards on _WinnerManagementPageState {
  Widget _buildWinnerCard(Map<String, dynamic> winner) {
    // ดึงข้อมูลจาก winner object โดยใช้ key ที่ตรงกับ API response
    final winnerBidderName = winner['winnerBidderName'] ?? 
                             winner['winnerName'] ?? 
                             'ไม่ระบุ';
    final winningAmount = winner['finalPrice'] ?? 
                         winner['winning_amount'] ?? 
                         0;
    final announcedAt = winner['winnerAnnouncedTime'] ?? 
                       winner['announced_at'] ?? 
                       '';
    final quotationDescription = winner['description'] ?? 
                                winner['quotationDescription'] ?? 
                                winner['title'] ?? 
                                winner['short_text'] ?? 
                                'ไม่ระบุ';
    final quantity = winner['quantity'] ?? '1';
    final cancelled = winner['resultStatus'] == 'cancelled';
    // ทาง cm-api: เลขเอกสาร ERP ('' = ERP ยังไม่ออก)
    final fromCm = winner['resultId'] != null;
    final erpRef = '${winner['erpPoRef'] ?? ''}';
    
    // ดึงรูปภาพ (ไม่เกิน 5 ภาพ)
    List<String> images = [];
    if (winner['images'] != null && winner['images'] is List) {
      images = List<String>.from(winner['images']);
    } else if (winner['quotation_image'] != null) {
      images = _parseQuotationImages(winner['quotation_image']);
    }
    
    // จำกัดไม่เกิน 5 ภาพ
    if (images.length > 5) {
      images = images.sublist(0, 5);
    }
    
    return Card(
      margin: EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        onTap: () => _showWinnerDetails(winner),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: context.bp.warn.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.emoji_events,
                      color: context.bp.warn,
                      size: 24,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          quotationDescription,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 4),
                        Text(
                          'จำนวน: $quantity',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.bp.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: (cancelled ? context.bp.bad : context.bp.ok).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      cancelled ? 'ยกเลิกแล้ว' : 'ประกาศแล้ว',
                      style: TextStyle(
                        fontSize: 12,
                        color: cancelled ? context.bp.bad : context.bp.ok,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              
              // รูปภาพ (ไม่เกิน 5 ภาพ)
              if (images.isNotEmpty) ...[
                SizedBox(height: 12),
                Container(
                  height: 100,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: images.length,
                    itemBuilder: (context, index) {
                      return Container(
                        margin: EdgeInsets.only(right: 8),
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: context.bp.line),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: AuctionImageWidget(
                            imagePath: images[index],
                            width: 100,
                            height: 100,
                            fit: BoxFit.cover,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              
              Divider(height: 24),
              
              // Winner Info - แสดงเฉพาะข้อมูลที่ต้องการ
              Row(
                children: [
                  Icon(Icons.person, size: 16, color: context.bp.muted),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ผู้ชนะ: $winnerBidderName',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.attach_money, size: 16, color: context.bp.ok),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ราคาที่ชนะ: ${Format.formatCurrency(winningAmount)}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: context.bp.ok,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.calendar_today, size: 16, color: context.bp.muted),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ประกาศเมื่อ: ${_formatDateTime(announcedAt)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.bp.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (fromCm) ...[
                SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 16, color: context.bp.muted),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        erpRef.isEmpty ? 'เอกสาร ERP: ยังไม่ออก' : 'เอกสาร ERP: $erpRef',
                        style: TextStyle(fontSize: 12, color: erpRef.isEmpty ? context.bp.warn : context.bp.text),
                      ),
                    ),
                  ],
                ),
              ],
              if (cancelled) ...[
                SizedBox(height: 8),
                Text('เหตุผลที่ยกเลิก: ${winner['cancelReason'] ?? ''}',
                    style: TextStyle(fontSize: 12, color: context.bp.bad)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingAuctionCard(Map<String, dynamic> auction) {
    final title = auction['title'] ?? 'ไม่ระบุชื่อสินค้า';
    final auctionId = auction['id'] ?? auction['quotation_sequence'] ?? 'ไม่ระบุ';
    final endDate = auction['auction_end_date'] ?? auction['auction_end_time'] ?? '';
    final quantity = auction['quantity'] ?? '1';
    
    // ดึงรูปภาพ
    List<String> images = [];
    if (auction['images'] != null && auction['images'] is List) {
      images = List<String>.from(auction['images']);
    } else if (auction['quotation_image'] != null) {
      images = _parseQuotationImages(auction['quotation_image']);
    }
    
    // จำกัดไม่เกิน 5 ภาพ
    if (images.length > 5) {
      images = images.sublist(0, 5);
    }
    
    return Card(
      margin: EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: context.bp.warn, width: 2),
      ),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.bp.warn.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.pending_actions,
                    color: context.bp.warn,
                    size: 24,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 4),
                      Text(
                        'จำนวน: $quantity | รหัส: $auctionId',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.bp.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.bp.warn.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'รอประกาศ',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.bp.warn,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            
            // รูปภาพ (ไม่เกิน 5 ภาพ)
            if (images.isNotEmpty) ...[
              SizedBox(height: 12),
              Container(
                height: 100,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: images.length,
                  itemBuilder: (context, index) {
                    return Container(
                      margin: EdgeInsets.only(right: 8),
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: context.bp.line),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: AuctionImageWidget(
                          imagePath: images[index],
                          width: 100,
                          height: 100,
                          fit: BoxFit.cover,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            
            Divider(height: 24),
            
            // End Date
            if (endDate.isNotEmpty) ...[
              Row(
                children: [
                  Icon(Icons.calendar_today, size: 16, color: context.bp.muted),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'หมดเวลาเมื่อ: ${_formatDateTime(endDate)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.bp.muted,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),
            ],
            
            // Announce Button · ทาง cm-api เซิร์ฟเวอร์ประกาศเองเมื่อหมดเวลา ไม่มีปุ่ม (B3)
            if (CmApi.enabled)
              Text('ระบบประกาศผู้ชนะอัตโนมัติเมื่อหมดเวลา',
                  key: const ValueKey('auto_announce_note'),
                  style: TextStyle(fontSize: 12, color: context.bp.muted))
            else
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _announceWinner(auctionId.toString()),
                icon: Icon(Icons.emoji_events),
                label: Text('ประกาศผู้ชนะ'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.bp.warn,
                  foregroundColor: context.bp.onStrong,
                  padding: EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
