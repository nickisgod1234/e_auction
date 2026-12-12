// แชท: แถบต้อนรับ ฟองข้อความ และรูปแบบเวลา · แยกจากหน้าหลักใน L2
part of '../chat_page.dart';

extension _ChatParts on _ChatPageState {
  Widget _buildWelcomeBanner() {
    final bp = context.bp;
    return Container(
      margin: EdgeInsets.all(12),
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bp.primarySoft,
        borderRadius: BorderRadius.circular(bp.radius),
        border: Border.all(color: bp.primary.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: bp.primary,
              borderRadius: BorderRadius.circular(bp.radiusSmall),
            ),
            child: Icon(
              Icons.access_time,
              color: bp.onPrimary,
              size: 24,
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'เวลาทำการ',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: bp.text,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'แอดมินจะทำงานช่วง 9:00 - 18:00 น.\nของวันจันทร์ - วันศุกร์',
                  style: TextStyle(
                    fontSize: 12,
                    color: bp.muted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage message) {
    // ใช้ is_mine จาก API หรือ fallback เป็น isFromUser
    final isMine = message.isMine ?? message.isFromUser;
    
    return Container(
      margin: EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: isMine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMine) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: context.bp.primary,
              child: Icon(
                Icons.support_agent,
                color: context.bp.onPrimary,
                size: 16,
              ),
            ),
            SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isMine
                    ? context.bp.primary
                    : context.bp.surfaceAlt,
                borderRadius: BorderRadius.circular(20).copyWith(
                  bottomLeft: isMine
                      ? Radius.circular(20)
                      : Radius.circular(4),
                  bottomRight: isMine
                      ? Radius.circular(4)
                      : Radius.circular(20),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.message,
                    style: TextStyle(
                      color: isMine ? context.bp.onPrimary : context.bp.text,
                      fontSize: 14,
                    ),
                  ),
                  SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatTime(message.createdAt),
                        style: TextStyle(
                          color: isMine
                              ? context.bp.onPrimary.withOpacity(0.7)
                              : context.bp.muted,
                          fontSize: 11,
                        ),
                      ),
                      // Read status สำหรับข้อความของตัวเอง
                      if (isMine) ...[
                        SizedBox(width: 4),
                        Icon(
                          message.isRead 
                            ? Icons.done_all  // อ่านแล้ว (ติ๊กสองอัน)
                            : Icons.done,     // ส่งแล้ว (ติ๊กอันเดียว)
                          size: 12,
                          color: message.isRead 
                            ? context.bp.onPrimary.withOpacity(0.8)  // จาง = อ่านแล้ว
                            : context.bp.onPrimary.withOpacity(0.5), // จางมาก = ส่งแล้วแต่ยังไม่อ่าน
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (isMine) ...[
            SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: context.bp.surfaceAlt,
              child: Icon(
                Icons.person,
                color: context.bp.muted,
                size: 16,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    // ถ้าเป็นวันเดียวกัน แสดงเวลา
    if (difference.inDays == 0) {
      return '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
    }
    // ถ้าเป็นวันอื่น แสดงวันที่และเวลา
    else {
      return '${timestamp.day}/${timestamp.month} ${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
    }
  }

  // Mark messages as read
}
