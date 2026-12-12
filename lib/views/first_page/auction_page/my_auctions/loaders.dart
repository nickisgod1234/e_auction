// หน้าประมูลของฉัน: โหลดรายการที่ชนะและที่กำลังประมูล · แยกจากหน้าหลักใน L2
part of '../my_auctions_page.dart';

extension _Loaders on _MyAuctionsPageState {
  // โหลดข้อมูลผู้ชนะของผู้ใช้จาก API
  Future<void> _loadUserWonAuctions() async {
    try {
      AppLog.d('🔍 DEBUG: Starting _loadUserWonAuctions...');
      _update(() {
        _isLoadingWonAuctions = true;
      });

      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final userId = prefs.getString('id') ?? '';
      AppLog.d('🔍 DEBUG: User ID for won auctions: "$userId"');

      if (userId.isEmpty) {
        AppLog.w('❌ DEBUG: User ID is empty for won auctions, returning early');
        _update(() {
          _wonAuctions = [];
          _isLoadingWonAuctions = false;
        });
        return;
      }

      AppLog.d('🔍 DEBUG: Calling WinnerService.getWinnersByUserId with userId: $userId');
      // ดึงข้อมูลผู้ชนะตาม user_id
      final result = await WinnerService.getWinnersByUserId(userId);
      if (!mounted) return;
      AppLog.d('🔍 DEBUG: WinnerService result: $result');

      if (result['status'] == 'success' && result['data'] != null) {
        final winners = result['data'] as List;
        AppLog.d('🔍 DEBUG: Winners data length: ${winners.length}');
        AppLog.d('🔍 DEBUG: Winners data: $winners');

        if (winners.isNotEmpty) {
          // แปลงข้อมูลเป็นรูปแบบที่ใช้ในแอป
          final convertedWinners = WinnerService.toWinners(winners);
          AppLog.d('ประมูลที่ชนะ: ${convertedWinners.length} รายการ');

          _update(() {
            _wonAuctions = convertedWinners;
            _isLoadingWonAuctions = false;
          });
        } else {
          AppLog.w('❌ DEBUG: Winners data is empty');
          _update(() {
            _wonAuctions = [];
            _isLoadingWonAuctions = false;
          });
        }
      } else {
        AppLog.w('❌ DEBUG: WinnerService result status is not success or data is null');
        AppLog.d('🔍 DEBUG: Result status: ${result['status']}');
        AppLog.d('🔍 DEBUG: Result data: ${result['data']}');
        _update(() {
          _wonAuctions = [];
          _isLoadingWonAuctions = false;
        });
        // T4: WinnerService ไม่โยน error แต่ตอบ status=error (เช่นเน็ตหลุด) ให้บอกผู้ใช้ด้วย
        if (result['status'] == 'error') {
          showAppError(context, AppError.from(result['message']?.toString() ?? ''), onRetry: _reloadLists);
        }
      }
    } catch (e) {
      if (!mounted) return;
      AppLog.w('❌ DEBUG: Error in _loadUserWonAuctions: $e');
      _update(() {
        _wonAuctions = [];
        _isLoadingWonAuctions = false;
      });
      // T4: บอกผู้ใช้ว่าโหลดไม่สำเร็จ (เดิมรายการว่างเงียบๆ ดูเหมือนไม่มีประมูล)
      showAppError(context, e, onRetry: _reloadLists);
    }
  }

  // โหลดประวัติการประมูลของผู้ใช้จาก API
  Future<void> _loadUserBidHistory() async {
    try {
      AppLog.d('🔍 DEBUG: Starting _loadUserBidHistory...');
      _update(() {
        _isLoadingActiveBids = true;
      });

      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final userId = prefs.getString('id') ?? '';
      AppLog.d('🔍 DEBUG: User ID from SharedPreferences: "$userId"');

      if (userId.isEmpty) {
        AppLog.w('❌ DEBUG: User ID is empty, returning early');
        _update(() {
          _activeBids = [];
          _isLoadingActiveBids = false;
        });
        return;
      }

      AppLog.d('🔍 DEBUG: Calling UserBidHistoryService.getUserBidHistory with userId: $userId');
      // ดึงประวัติการประมูลจาก API
      final result = await UserBidHistoryService.getUserBidHistory(userId);
      if (!mounted) return;
      AppLog.d('🔍 DEBUG: API result: $result');

      if (result['status'] == 'success' && result['data'] != null) {
        final bidHistory = result['data']['bid_history'] as List;
        AppLog.d('🔍 DEBUG: Bid history length: ${bidHistory.length}');
        AppLog.d('🔍 DEBUG: Bid history data: $bidHistory');

        if (bidHistory.isNotEmpty) {
          // เหลือราคาที่ดีที่สุดของฉันต่อประมูล (AS02 ต่ำสุด · อื่นๆ สูงสุด · เดิมเลือกสูงสุดเสมอ)
          final uniqueBids = BidRecord.bestPerAuction(UserBidHistoryService.toBidRecords(bidHistory));
          AppLog.d('ประมูลของฉัน: ${uniqueBids.length} รายการ');

          _update(() {
            _activeBids = uniqueBids;
            _isLoadingActiveBids = false;
          });

          // ปิดการ auto check และประกาศผู้ชนะอัตโนมัติ (เพราะสินค้ามีเยอะ)
          // await _checkAndAnnounceWinners(uniqueBids, userId);
        } else {
          AppLog.w('❌ DEBUG: Bid history is empty');
          _update(() {
            _activeBids = [];
            _isLoadingActiveBids = false;
          });
        }
      } else {
        AppLog.w('❌ DEBUG: API result status is not success or data is null');
        AppLog.d('🔍 DEBUG: Result status: ${result['status']}');
        AppLog.d('🔍 DEBUG: Result data: ${result['data']}');
        _update(() {
          _activeBids = [];
          _isLoadingActiveBids = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      AppLog.w('❌ DEBUG: Error in _loadUserBidHistory: $e');
      _update(() {
        _activeBids = [];
        _isLoadingActiveBids = false;
      });
      // T4: บอกผู้ใช้ว่าโหลดไม่สำเร็จ (เดิมรายการว่างเงียบๆ ดูเหมือนไม่มีประมูล)
      showAppError(context, e, onRetry: _reloadLists);
    }
  }
}
