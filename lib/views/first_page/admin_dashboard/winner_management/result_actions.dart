// หน้าจัดการผู้ชนะ: คืนผล / ประกาศผู้เสนอถัดไป / ประวัติ (ทาง cm-api · กล่อง WR WN WH ของ flow ขั้น 6)
// ปุ่มแสดงตาม actions จากเซิร์ฟเวอร์ (can_cancel / can_restore / can_announce_next) · logic อยู่บนเซิร์ฟเวอร์ตัวเดียวกับเว็บหลังบ้าน
part of '../winner_management_page.dart';

extension _ResultActions on _WinnerManagementPageState {
  /// ปุ่มของผล 1 แถว ตาม actions (เซิร์ฟเวอร์รุ่นก่อนไม่มี actions → ยกเลิกได้เมื่อยังไม่ยกเลิก แบบเดิม)
  List<Widget> _resultActionButtons(Map<String, dynamic> winner) {
    final actions = WinnerActions(winner['resultActions'] is Map ? Map<String, dynamic>.from(winner['resultActions'] as Map) : null);
    final cancelled = winner['resultStatus'] == 'cancelled';
    final canCancel = actions.known ? actions.canCancel : !cancelled;
    final superseded = winner['supersededByResultId'] != null;
    Widget button(String key, String label, IconData icon, VoidCallback onPressed, {Color? color}) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: ValueKey(key),
              style: OutlinedButton.styleFrom(foregroundColor: color),
              onPressed: onPressed,
              icon: Icon(icon),
              label: Text(label),
            ),
          ),
        );
    return [
      if (superseded)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('ประกาศผู้เสนอถัดไปแทนแล้ว (ผลนี้คืนไม่ได้อีก)', style: TextStyle(color: context.bp.muted, fontSize: 13)),
        ),
      if (canCancel)
        button('result-cancel', 'ยกเลิกผลประมูล', Icons.cancel_outlined, () => _cancelResult(winner), color: context.bp.bad),
      if (actions.canRestore) button('result-restore', 'คืนผล', Icons.undo, () => _restoreResult(winner), color: context.bp.ok),
      if (actions.canAnnounceNext)
        button('result-next', 'ประกาศผู้เสนอถัดไป', Icons.skip_next_outlined, () => _announceNext(winner, actions)),
      if (cancelled && !actions.canAnnounceNext && actions.nextDisabledReason.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('ประกาศผู้เสนอถัดไปไม่ได้: ${actions.nextDisabledReason}',
              style: TextStyle(color: context.bp.warn, fontSize: 13)),
        ),
      button('result-history', 'ประวัติยกเลิก/คืนผล', Icons.history, () => _showResultHistory(winner)),
    ];
  }

  /// ทำคำสั่งกับผล → ปิดป๊อปอัปรายละเอียด → แจ้ง → โหลดทั้ง 2 แท็บใหม่ · ไม่สำเร็จแสดงข้อความจากเซิร์ฟเวอร์ (ป๊อปอัปยังเปิด)
  Future<void> _runResultAction(Future<void> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      Navigator.of(context).pop(); // ปิดป๊อปอัปรายละเอียดผู้ชนะ
      _showSuccessSnackBar(done);
      await Future.wait([_loadWinners(), _loadCancelled()]);
    } catch (e) {
      if (mounted) _showErrorSnackBar(AppError.from(e).message);
    }
  }

  /// คืนผล: ใส่เหตุผล (บังคับ 3–500) → POST restore · ผู้ชนะเดิมกลับเป็นผู้ชนะ (หักคูปองกลับถ้ายังใช้ได้)
  Future<void> _restoreResult(Map<String, dynamic> winner) async {
    final resultId = int.tryParse('${winner['resultId'] ?? ''}');
    if (resultId == null) return;
    final reason = await promptAdminText(
      context,
      title: 'คืนผลประมูล',
      message: '${winner['title'] ?? ''}\nผู้ชนะเดิม (${winner['winnerName'] ?? winner['winnerBidderName'] ?? ''}) กลับเป็นผู้ชนะ '
          'ระบบแจ้งผู้ชนะ ส่งผลให้ ERP และหักคูปองที่คืนไปกลับ (ถ้ายังใช้ได้)',
      label: 'เหตุผล (อย่างน้อย 3 ตัวอักษร)',
      confirm: 'ยืนยันคืนผล',
      maxLength: 500,
      validator: (v) => v.length < 3 ? 'กรุณาใส่เหตุผลอย่างน้อย 3 ตัวอักษร' : null,
    );
    if (reason == null || !mounted) return;
    await _runResultAction(() => WinnerService.restoreResult(resultId, reason), 'คืนผลประมูลแล้ว');
  }

  /// ประกาศผู้เสนอถัดไป: ยืนยันพร้อมแสดงผู้เสนอถัดไปและยอด → POST next (เหตุผลไม่บังคับ) · ผลเดิมคืนไม่ได้อีก
  Future<void> _announceNext(Map<String, dynamic> winner, WinnerActions actions) async {
    final resultId = int.tryParse('${winner['resultId'] ?? ''}');
    if (resultId == null) return;
    final next = actions.nextCandidate;
    final who = next == null
        ? 'ผู้เสนอราคาอันดับถัดไป'
        : 'สมาชิก #${next['customer_id'] ?? '-'} ยอด ${Format.formatCurrency(double.tryParse('${next['amount'] ?? 0}') ?? 0)}';
    final reason = await promptAdminText(
      context,
      title: 'ประกาศผู้เสนอถัดไป',
      message: '${winner['title'] ?? ''}\nผู้ชนะใหม่: $who\n'
          'ประกาศแล้วคืนผลให้ผู้ชนะเดิมไม่ได้อีก ระบบแจ้งผู้ชนะใหม่และส่งผลให้ ERP',
      label: 'เหตุผล (ไม่บังคับ)',
      confirm: 'ยืนยันประกาศ',
      maxLength: 500,
    );
    if (reason == null || !mounted) return;
    await _runResultAction(
        () => WinnerService.announceNextWinner(resultId, reason: reason), 'ประกาศผู้เสนอถัดไปแล้ว');
  }

  /// ประวัติยกเลิก/คืนผล/ประกาศถัดไป (ใหม่สุดก่อน)
  Future<void> _showResultHistory(Map<String, dynamic> winner) async {
    final resultId = int.tryParse('${winner['resultId'] ?? ''}');
    if (resultId == null) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ประวัติยกเลิก/คืนผล'),
        content: SizedBox(
          width: double.maxFinite,
          child: FutureBuilder<WinnerHistory>(
            future: WinnerService.resultHistory(resultId),
            builder: (context, snap) {
              if (snap.hasError) {
                return Text(AppError.from(snap.error!).message, style: TextStyle(color: context.bp.bad));
              }
              if (!snap.hasData) {
                return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
              }
              final events = snap.data!.events;
              if (events.isEmpty) return Text('ยังไม่มีประวัติ', style: TextStyle(color: context.bp.muted));
              return ListView.separated(
                shrinkWrap: true,
                itemCount: events.length,
                separatorBuilder: (_, __) => Divider(height: 16, color: context.bp.line),
                itemBuilder: (context, i) {
                  final e = events[i];
                  final color = switch (e.event) {
                    'cancelled' => context.bp.bad,
                    'restored' => context.bp.ok,
                    _ => context.bp.primary,
                  };
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${e.label} · รุ่น ${e.version}', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
                    Text('${adminDate(e.createdAt)} · ${e.actorName}', style: TextStyle(color: context.bp.muted, fontSize: 12)),
                    if (e.reason.isNotEmpty) Text('เหตุผล: ${e.reason}', style: TextStyle(color: context.bp.text)),
                    if (e.couponNote.isNotEmpty)
                      Text(e.couponNote, style: TextStyle(color: context.bp.muted, fontSize: 12)),
                  ]);
                },
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('ปิด'))],
      ),
    );
  }
}
