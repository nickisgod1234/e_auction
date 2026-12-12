import 'admin_api.dart';

/// แคมเปญ push 1 รายการ (`GET /biddee/admin/campaigns`)
class AdminCampaign {
  AdminCampaign(this.json);

  final Map<String, dynamic> json;

  int get id => json.integer('id');
  String get name => json.str('name');
  String get segment => json.str('segment');
  String get segmentLabel => json.str('segment_label').isEmpty ? segment : json.str('segment_label');
  String get title => json.str('title');
  String get body => json.str('body');
  int? get auctionId => json.intOrNull('auction_id');

  /// draft · scheduled · sending · sent · cancelled · failed
  String get status => json.str('status');
  DateTime? get scheduledAt => json.time('scheduled_at');
  DateTime? get sentAt => json.time('sent_at');
  int get recipients => json.integer('recipients_count');
  int get failed => json.integer('failed_count');

  /// แก้ได้เฉพาะร่าง/ตั้งเวลา
  bool get editable => status == 'draft' || status == 'scheduled';
  bool get canSend => editable;
  bool get canCancel => status == 'scheduled';

  static const statusLabels = {
    'draft': 'ร่าง',
    'scheduled': 'ตั้งเวลา',
    'sending': 'กำลังส่ง',
    'sent': 'ส่งแล้ว',
    'cancelled': 'ยกเลิก',
    'failed': 'ส่งไม่สำเร็จ',
  };
  String get statusLabel => statusLabels[status] ?? status;
}

/// กลุ่มผู้รับ (นับทุกคนยกเว้นคนที่ปิดรับข่าวสาร)
class CampaignSegment {
  const CampaignSegment(this.key, this.label, this.count);
  final String key;
  final String label;
  final int count;
}

/// แคมเปญ push จากเมนูแอดมินในแอป (gaps ข้อ 8) · ส่งถึงทุกคนยกเว้นคนที่ปิดรับข่าวสาร (เซิร์ฟเวอร์กรอง)
class AdminCampaignService {
  const AdminCampaignService();

  static const _base = '/biddee/admin/campaigns';

  Future<List<AdminCampaign>> list({String? status}) async =>
      (await AdminApi.list(_base, {'status': status, 'per_page': 100})).map(AdminCampaign.new).toList();

  Future<List<CampaignSegment>> segments() async => (await AdminApi.list('$_base/segments'))
      .map((s) => CampaignSegment(s.str('key'), s.str('label'), s.integer('count')))
      .toList();

  /// สร้าง · ไม่มี [scheduledAt] = ร่าง
  Future<AdminCampaign> create({
    required String name,
    required String segment,
    required String title,
    required String body,
    int? auctionId,
    DateTime? scheduledAt,
  }) async =>
      AdminCampaign(await AdminApi.map('POST', _base,
          body: _fields(name, segment, title, body, auctionId, scheduledAt)));

  /// แก้ (เฉพาะร่าง/ตั้งเวลา · ไม่ใช่ได้ `CAMPAIGN_LOCKED`)
  Future<AdminCampaign> update(
    int id, {
    required String name,
    required String segment,
    required String title,
    required String body,
    int? auctionId,
    DateTime? scheduledAt,
  }) async =>
      AdminCampaign(await AdminApi.map('PUT', '$_base/$id',
          body: _fields(name, segment, title, body, auctionId, scheduledAt)));

  /// ส่งทันที (ครั้งเดียว)
  Future<AdminCampaign> send(int id) async => AdminCampaign(await AdminApi.map('POST', '$_base/$id/send'));

  /// ยกเลิกที่ตั้งเวลาไว้ · ไม่ได้ตั้งเวลาได้ `CAMPAIGN_NOT_SCHEDULED`
  Future<AdminCampaign> cancel(int id) async => AdminCampaign(await AdminApi.map('POST', '$_base/$id/cancel'));

  static Map<String, Object?> _fields(
          String name, String segment, String title, String body, int? auctionId, DateTime? scheduledAt) =>
      {
        'name': name.trim(),
        'segment': segment,
        'title': title.trim(),
        'body': body.trim(),
        'legacy_quotation_id': auctionId,
        'scheduled_at': scheduledAt?.toUtc().toIso8601String(),
      };
}
