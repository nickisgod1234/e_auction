// หน้าแรก: ช่องค้นหา การ์ด error/ว่าง และแท็บรายการ · แยกจากหน้าหลักใน L2
part of '../home_screen.dart';

extension _FeedParts on _HomeScreenState {
  Widget _buildSearchField() {
    // ช่องค้นหาบนแถบหัว: พื้นโปร่งและตัวอักษรสีบนแถบหัวของธีม (เดิมใช้สีตัวอักษรปกติ บนแถบหัวสีเข้มอ่านไม่ออก)
    final onHeader = context.bp.onHeader;
    return TextField(
      controller: _searchController,
      autofocus: true,
      cursorColor: onHeader,
      decoration: InputDecoration(
        hintText: 'ค้นหาจากชื่อสินค้า...',
        hintStyle: TextStyle(color: onHeader.withValues(alpha: .6)),
        filled: true,
        fillColor: onHeader.withValues(alpha: .12),
        isDense: true,
        prefixIcon: Icon(Icons.search, color: onHeader.withValues(alpha: .7), size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      style: TextStyle(color: onHeader, fontSize: 16),
      onChanged: _handleSearch,
      textInputAction: TextInputAction.search,
    );
  }

  Widget _buildErrorCard(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          height: 200,
          padding: EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, color: context.bp.bad, size: 32),
              SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.bp.bad, fontSize: 12),
              ),
              SizedBox(height: 8),
              ElevatedButton(
                onPressed: _refreshData,
                child: Text('ลองใหม่', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyCard(String message, {IconData icon = Icons.inbox_outlined}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          height: 200,
          padding: EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: context.bp.muted, size: 32),
              SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.bp.muted, fontSize: 14, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }



  Widget _buildFeedTab(int index, String label) {
    final selected = _feedIndex == index;
    final color = context.customTheme.primaryColor;
    return Expanded(
      child: InkWell(
        onTap: () => _update(() => _feedIndex = index),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? color : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? color : context.bp.muted,
            ),
          ),
        ),
      ),
    );
  }

  bool _feedLoading() {
    return _feedIndex == 0 ? _isLoadingCurrent : _isLoadingUpcoming;
  }

  List<Auction> _feedItems(List<Auction> current, List<Auction> upcoming) {
    return _feedIndex == 0 ? current : upcoming;
  }
}
