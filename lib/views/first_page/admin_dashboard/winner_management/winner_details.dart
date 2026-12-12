// หน้าจัดการผู้ชนะ: ป๊อปอัปรายละเอียดผู้ชนะ · แยกจากหน้าหลักใน L2
part of '../winner_management_page.dart';

extension _WinnerDetails on _WinnerManagementPageState {
  void _showWinnerDetails(Map<String, dynamic> winner) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
          padding: EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.emoji_events, color: Colors.amber, size: 28),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'รายละเอียดผู้ชนะ',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Divider(),
                SizedBox(height: 16),
                
                // ข้อมูลสินค้า
                _buildDetailSection(
                  'ข้อมูลสินค้า',
                  [
                    _buildDetailRow('ชื่อสินค้า', winner['title'] ?? 'ไม่ระบุ'),
                    _buildDetailRow('รหัสการประมูล', winner['auctionId'] ?? 'ไม่ระบุ'),
                    _buildDetailRow('ราคาที่ชนะ', Format.formatCurrency(winner['finalPrice'] ?? 0)),
                    _buildDetailRow('วันที่สิ้นสุด', _formatDateTime(winner['auctionEndTime'])),
                  ],
                ),
                
                SizedBox(height: 16),
                
                // ข้อมูลผู้ชนะ
                _buildDetailSection(
                  'ข้อมูลผู้ชนะ',
                  [
                    _buildDetailRow('ชื่อ-นามสกุล', winner['winnerName'] ?? 'ไม่ระบุ'),
                    // ทาง cm-api: เบอร์ปิดบัง กด "ดูเบอร์" แล้วคัดลอก/โทรได้ (ลง audit) · ทางเดิมแสดงตามเดิม
                    if (winner['resultId'] != null)
                      _WinnerPhoneRow(winner: winner, label: (child) => _buildDetailRowWidget('เบอร์โทรศัพท์', child))
                    else
                      _buildDetailRow('เบอร์โทรศัพท์', winner['winnerPhone'] ?? 'ไม่ระบุ'),
                    _buildDetailRow('อีเมล', winner['winnerEmail'] ?? 'ไม่ระบุ'),
                    _buildDetailRow('ที่อยู่', winner['winnerFullAddress'] ?? winner['winnerAddress'] ?? 'ไม่ระบุ'),
                    _buildDetailRow('วันที่ประกาศ', _formatDateTime(winner['winnerAnnouncedTime'])),
                  ],
                ),
                // ทาง cm-api: เลขเอกสาร ERP · ยกเลิกผล
                if (winner['resultId'] != null) ...[
                  SizedBox(height: 16),
                  _buildDetailSection(
                    'สถานะผล',
                    [
                      _buildDetailRow('เอกสาร ERP',
                          '${winner['erpPoRef'] ?? ''}'.isEmpty ? 'ยังไม่ออก' : '${winner['erpPoRef']}'),
                      if (winner['resultVersion'] != null) _buildDetailRow('รุ่นของผล', '${winner['resultVersion']}'),
                      if (winner['replacesResultId'] != null) _buildDetailRow('แทนผลเดิม', '#${winner['replacesResultId']}'),
                      if (winner['resultStatus'] == 'cancelled') ...[
                        _buildDetailRow('ยกเลิกเมื่อ', _formatDateTime(winner['cancelledAt'])),
                        _buildDetailRow('เหตุผล', '${winner['cancelReason'] ?? ''}'),
                      ],
                    ],
                  ),
                  // ปุ่มตาม actions ของเซิร์ฟเวอร์: ยกเลิกผล · คืนผล · ประกาศผู้เสนอถัดไป · ประวัติ
                  SizedBox(height: 8),
                  ..._resultActionButtons(winner),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: context.bp.primary,
          ),
        ),
        SizedBox(height: 8),
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.bp.bg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) => _buildDetailRowWidget(
        label,
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      );

  Widget _buildDetailRowWidget(String label, Widget value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: context.bp.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(child: value),
        ],
      ),
    );
  }
}

/// เบอร์ผู้ชนะ (ทาง cm-api): แสดงแบบปิดบัง · "ดูเบอร์" → POST reveal-phone (ลง audit) → เบอร์เต็ม + คัดลอก/โทร
/// เบอร์เต็มอยู่แค่ในป๊อปอัปนี้ ไม่เก็บไว้ในเครื่อง
class _WinnerPhoneRow extends StatefulWidget {
  const _WinnerPhoneRow({required this.winner, required this.label});

  final Map<String, dynamic> winner;
  final Widget Function(Widget child) label;

  @override
  State<_WinnerPhoneRow> createState() => _WinnerPhoneRowState();
}

class _WinnerPhoneRowState extends State<_WinnerPhoneRow> {
  String? _phone;
  bool _busy = false;

  Future<void> _reveal() async {
    final resultId = int.tryParse('${widget.winner['resultId'] ?? ''}');
    if (resultId == null) return;
    setState(() => _busy = true);
    try {
      final phone = await WinnerService.revealWinnerPhone(resultId);
      if (mounted) setState(() => _phone = phone.isEmpty ? null : phone);
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.winner;
    final masked = '${w['winnerPhoneMasked'] ?? ''}'.isNotEmpty ? '${w['winnerPhoneMasked']}' : '${w['winnerPhone'] ?? ''}';
    final phone = _phone;
    final style = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: context.bp.text);
    if (phone != null) {
      return widget.label(Row(children: [
        Expanded(child: SelectableText(phone, key: const ValueKey('winner-phone-full'), style: style)),
        IconButton(
          key: const ValueKey('winner-phone-copy'),
          tooltip: 'คัดลอกเบอร์',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: phone));
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('คัดลอกเบอร์แล้ว')));
          },
        ),
        IconButton(
          key: const ValueKey('winner-phone-call'),
          tooltip: 'โทร',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.call, size: 18),
          onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
        ),
      ]));
    }
    return widget.label(Row(children: [
      Expanded(child: Text(masked.isEmpty ? 'ไม่ระบุ' : masked, style: style)),
      if (w['canRevealPhone'] == true)
        TextButton(
          key: const ValueKey('winner-phone-reveal'),
          onPressed: _busy ? null : _reveal,
          child: Text(_busy ? 'กำลังโหลด...' : 'ดูเบอร์'),
        ),
    ]));
  }
}
