// ประมูลของฉัน: การ์ดรายการที่ชนะ (กดดูรายละเอียด / กรอกข้อมูลผู้ชนะ) · แยกจากหน้าหลักใน L2
part of '../my_auctions_widgets.dart';

/// ป้ายใต้ชื่อการ์ด: AS03 = "จองได้ N ชิ้น" (ไม่มีจำนวน = "จองสำเร็จ") · ประเภทอื่น = "ชนะการประมูล"
String _wonLabel(Map<String, dynamic> auction) {
  if ('${auction['quotationTypeCode'] ?? ''}' != 'AS03') return 'ชนะการประมูล';
  final q = int.tryParse('${auction['reservedQuantity'] ?? ''}');
  return q == null || q <= 0 ? 'จองสำเร็จ' : 'จองได้ $q ชิ้น';
}

Widget buildWonAuctionCard(
  BuildContext context,
  Map<String, dynamic> auction,
  Future<bool> Function() hasWinnerInfo,
  Future<void> Function(Map<String, dynamic>) loadProfileAndShowDialog,
) {
  return InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () async {
      final productService = ProductService(baseUrl: Config.apiUrlAuction);
      final quotationId =
          auction['quotation_more_information_id'] ?? auction['id'];

      // ดึงข้อมูลจาก getAllQuotations() เหมือนหน้า home
      final allQuotations = await productService.getAllQuotations();

      // หา quotation ที่ตรงกับ ID
      final matchingQuotation = allQuotations?.firstWhere(
        (q) =>
            q['quotation_more_information_id']?.toString() ==
            quotationId.toString(),
        orElse: () => <String, dynamic>{},
      );

      Map<String, dynamic> formattedAuctionData;
      if (matchingQuotation != null && matchingQuotation.isNotEmpty) {
        formattedAuctionData = productService.convertToAppFormat(matchingQuotation);
      } else {
        formattedAuctionData = Map<String, dynamic>.from(auction);
      }

      // ผลประมูล + ชื่อที่ผู้ใช้กรอกในฟอร์ม (SharedPreferences) · AS03 ได้จำนวน/ยอดรวมที่ฉันจองจากผล (WinnerService.applyResult)
      try {
        final prefs = await SharedPreferences.getInstance();
        final saved = {
          'winner_firstname': prefs.getString('winner_firstname') ?? '',
          'winner_lastname': prefs.getString('winner_lastname') ?? '',
          'winner_phone': prefs.getString('winner_phone') ?? '',
        };
        // AS03 ของแท็บชนะมีจำนวนที่ฉันจองอยู่แล้ว ใช้เป็นค่าตั้งต้นถ้าผลไม่มี
        for (final k in const ['quotationTypeCode', 'reservedQuantity']) {
          if (auction[k] != null) formattedAuctionData[k] = auction[k];
        }
        final hasSaved = saved['winner_firstname']!.isNotEmpty || saved['winner_lastname']!.isNotEmpty;
        final isAs03 = '${auction['quotationTypeCode'] ?? formattedAuctionData['quotation_type_code'] ?? ''}' == 'AS03';
        final winnerData = hasSaved && !isAs03
            ? null
            : await WinnerService.getWinnerByAuctionId(quotationId.toString());
        formattedAuctionData = WinnerService.applyResult(formattedAuctionData, winnerData, savedName: saved);
      } catch (e) {
        // ไม่ต้อง throw error ให้ user เห็น
        AppLog.w('Error fetching winner data: $e');
      }

      if (!context.mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => DetailCompleted(auctionData: formattedAuctionData),
        ),
      );
    },
    child: Container(
      margin: EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: context.bp.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(10),
        child: Row(
          children: [
            // Image
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: FutureBuilder<String>(
                future: getAuctionImageWithFallback(auction),
                builder: (context, snapshot) {
                  final imageUrl = snapshot.data ?? 'assets/images/noimage.jpg';
                  return _buildAuctionImage(imageUrl, width: 60, height: 60);
                },
              ),
            ),
            SizedBox(width: 12),
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    auction['title'],
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      color: context.bp.text,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      Icon(Icons.emoji_events,
                          size: 14, color: context.bp.ok),
                      SizedBox(width: 4),
                      Text(
                        // AS03 ผู้จองทุกคนได้ตามที่จอง แสดงจำนวนของฉันแทนคำว่าชนะ
                        _wonLabel(auction),
                        style: TextStyle(
                          fontSize: 12,
                          color: context.bp.ok,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '${'${auction['quotationTypeCode'] ?? ''}' == 'AS03' ? 'ยอดรวม' : 'ราคาสุดท้าย'}: ${Format.formatCurrency(auction['finalPrice'])}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.bp.text,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    // ข้อมูลไหนว่างไม่ต้องแสดง (ไม่ให้เหลือจุดคั่นลอย)
                    [auction['completedDate'], auction['sellerName']]
                        .map((v) => '${v ?? ''}'.trim())
                        .where((v) => v.isNotEmpty)
                        .join(' • '),
                    style: TextStyle(fontSize: 12, color: context.bp.muted),
                  ),
                  SizedBox(height: 8),
                  if (auction['paymentStatus'] == 'pending')
                    FutureBuilder<bool>(
                      future: _isAppleTestAccount(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          // ระหว่างตรวจข้อมูลผู้ชนะไม่แสดงวงโหลดเล็กๆ (เดิมเห็นเป็นจุดลอยใต้แถว · รายงานไล่ใช้แอปข้อ 11)
                          return const SizedBox.shrink();
                        }
                        final isAppleTest = snapshot.data ?? false;

                        // ไม่แสดงปุ่มกรอกข้อมูลสำหรับ Apple test account
                        if (isAppleTest) {
                          return Container(
                            padding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: context.bp.bg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: context.bp.line),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.info,
                                    size: 16, color: context.bp.muted),
                                SizedBox(width: 4),
                                Text(
                                  'บัญชีทดสอบ',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.bp.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        return FutureBuilder<bool>(
                          future: hasWinnerInfo(),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              // ระหว่างตรวจข้อมูลผู้ชนะไม่แสดงวงโหลดเล็กๆ (เดิมเห็นเป็นจุดลอยใต้แถว · รายงานไล่ใช้แอปข้อ 11)
                          return const SizedBox.shrink();
                            }
                            final hasCompleteInfo = snapshot.data ?? false;
                            if (hasCompleteInfo) {
                              return Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.grey[300],
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow: [
                                          BoxShadow(
                                            color:
                                                Colors.black.withOpacity(0.08),
                                            blurRadius: 8,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: () async {
                                            if (await validateWinnerInfo(
                                                context)) {
                                              if (!context.mounted) return;
                                              dialogs.AuctionDialogs.showPaymentDialog(
                                                  context, auction);
                                            }
                                          },
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(
                                                vertical: 4, horizontal: 0),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(Icons.credit_card,
                                                    color: context.bp.text,
                                                    size: 16),
                                                SizedBox(width: 2),
                                                Text(
                                                  'ติดต่อชำระเงิน',
                                                  style: TextStyle(
                                                    color: context.bp.text,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  TextButton.icon(
                                    onPressed: () async {
                                      await loadProfileAndShowDialog(auction);
                                    },
                                    icon: Icon(Icons.edit,
                                        size: 16, color: context.bp.muted),
                                    label: Text('แก้ไขข้อมูลผู้ชนะ',
                                        style: TextStyle(
                                            color: context.bp.muted,
                                            fontWeight: FontWeight.w600)),
                                    style: TextButton.styleFrom(
                                      foregroundColor: context.bp.muted,
                                      padding: EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8),
                                    ),
                                  ),
                                ],
                              );
                            } else {
                              return ElevatedButton.icon(
                                onPressed: () async {
                                  await loadProfileAndShowDialog(auction);
                                },
                                icon: Icon(Icons.edit,
                                    size: 16, color: context.bp.text),
                                label: Text('กรอกข้อมูลผู้ชนะ',
                                    style: TextStyle(color: context.bp.text)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: context.bp.surface,
                                  foregroundColor: context.bp.text,
                                  padding: EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  elevation: 4,
                                  shadowColor: Colors.black.withOpacity(0.3),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
                  if (auction['paymentStatus'] == 'paid')
                    Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.green[100],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green[300]!),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_circle,
                              size: 16, color: Colors.green[600]),
                          SizedBox(width: 4),
                          Text(
                            'ชำระเงินแล้ว',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.green[600],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            // Status
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.green,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'ชนะ',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
