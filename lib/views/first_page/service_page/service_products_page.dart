import 'package:e_auction/models/technician_contact.dart';
import 'package:e_auction/models/technician_profile.dart';
import 'package:e_auction/services/technician_contact_store.dart';
import 'package:e_auction/services/technician_profile_store.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:e_auction/views/first_page/service_page/skill_icon.dart';
import 'package:e_auction/views/first_page/service_page/technician_image.dart';
import 'package:e_auction/views/first_page/service_page/service_job_form_page.dart';
import 'package:e_auction/views/first_page/service_page/service_jobs_tab.dart';
import 'package:e_auction/views/first_page/service_page/technician_detail_page.dart';
import 'package:e_auction/views/first_page/service_page/technician_register_page.dart';
import 'package:flutter/material.dart';

/// รายการช่างที่อนุมัติแล้วสำหรับผู้ใช้ทั่วไป
/// ทางลงทะเบียนเป็นช่างอยู่ข้างปุ่มรีเฟรชด้านบน
///
/// [embedded] = แสดงเป็นแท็บในหน้าแรก (แตะ "บริการ" บนแถบล่าง) แถบล่างยังอยู่ ไม่มีปุ่มย้อนกลับบนหัว
/// (ยกเว้นตอนอยู่ในหน้าหมวด ปุ่มย้อนกลับพากลับหน้ารวมหมวด) · ทางเข้าอื่น (แจ้งเตือน) ยังเปิดเป็นหน้าใหม่
class ServiceProductsPage extends StatefulWidget {
  const ServiceProductsPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<ServiceProductsPage> createState() => ServiceProductsPageState();
}

class ServiceProductsPageState extends State<ServiceProductsPage> {
  List<TechnicianProfile> _approved = [];
  Map<String, List<TechnicianReview>> _reviews = {};
  TechnicianProfile? _mine;
  String? _skill;

  /// งานย่อยที่แตะมา (เช่น ล้างแอร์) · null = เปิดทั้งหมวด
  SkillSample? _sample;
  int _section = 0;
  bool _isLoading = true;
  String? _errorMessage;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    final ownerId = await UserDataManager.getID();
    late final List<TechnicianProfile> profiles;
    try {
      profiles = await TechnicianProfileStore.loadAll();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
      return;
    }
    late final List<TechnicianReview> reviews;
    try {
      reviews = await TechnicianContactStore.loadReviews();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
      return;
    }
    if (!mounted) return;
    final grouped = <String, List<TechnicianReview>>{};
    for (final review in reviews) {
      grouped.putIfAbsent(review.technicianOwnerId, () => []).add(review);
    }
    setState(() {
      _approved = profiles.where((profile) => profile.status == 1).toList();
      _reviews = grouped;
      _mine = ownerId == null || ownerId.isEmpty
          ? null
          : profiles.cast<TechnicianProfile?>().firstWhere(
                (profile) => profile?.ownerId == ownerId,
                orElse: () => null,
              );
      _isLoading = false;
    });
  }

  _Rating? _ratingOf(String ownerId) {
    final reviews = _reviews[ownerId];
    if (reviews == null || reviews.isEmpty) return null;
    final total = reviews.fold<int>(0, (sum, review) => sum + review.stars);
    return _Rating(total / reviews.length, reviews.length);
  }

  bool _matches(TechnicianProfile profile, String skill) {
    if (!profile.skills.contains(skill)) return false;
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    final text = '${profile.displayName} ${profile.serviceArea} ${profile.skills.join(' ')}'
        .toLowerCase();
    return text.contains(query);
  }

  List<TechnicianProfile> _profilesFor(String skill) {
    return _approved.where((profile) => _matches(profile, skill)).toList();
  }

  bool _sectionVisible(String skill) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    if (skill.toLowerCase().contains(query)) return true;
    final samples = SkillSamples.bySkill[skill] ?? const <SkillSample>[];
    if (samples.any((sample) => sample.title.toLowerCase().contains(query))) {
      return true;
    }
    return _profilesFor(skill).isNotEmpty;
  }

  Future<void> _openRegister() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => TechnicianRegisterPage(existing: _mine),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _openMine() async {
    final mine = _mine;
    if (mine == null) {
      await _openRegister();
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TechnicianDetailPage(
          profile: mine,
          forOwner: true,
        ),
      ),
    );
    _load();
  }

  void _openCategory(String skill, [SkillSample? sample]) {
    setState(() {
      _skill = skill;
      _sample = sample;
    });
  }

  /// ปุ่มย้อนกลับของระบบตอนเป็นแท็บในหน้าแรก: อยู่ในหน้าหมวด → กลับหน้ารวมหมวดแล้วตอบ true (จัดการแล้ว)
  /// อยู่หน้ารวมแล้วตอบ false ให้หน้าแรกพากลับแท็บหน้าแรก
  bool handleBack() {
    if (_skill == null) return false;
    _closeCategory();
    return true;
  }

  void _closeCategory() {
    setState(() {
      _skill = null;
      _sample = null;
    });
  }

  Future<void> _postJob(String skill) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => ServiceJobFormPage(initialSkill: skill, initialTitle: _sample?.title),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _section = 1;
        _skill = null;
        _sample = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    // อยู่ในหน้าหมวด ปุ่มย้อนกลับ (แถบหัวและปุ่มของระบบ) กลับไปหน้ารวมหมวดก่อน
    // ตอนเป็นแท็บในหน้าแรก หน้าแรกเป็นคนรับปุ่มย้อนกลับแล้วเรียก handleBack (กันจัดการซ้ำสองที่)
    return PopScope(
      canPop: widget.embedded || _skill == null,
      onPopInvokedWithResult: widget.embedded
          ? null
          : (didPop, _) {
              if (!didPop) _closeCategory();
            },
      child: Scaffold(
      backgroundColor: context.bp.bg,
      appBar: AppBar(
        title: const Text(
          'บริการ',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        // เป็นแท็บ: หน้ารวมไม่มีปุ่มย้อนกลับ · หน้าหมวดมีปุ่มกลับหน้ารวม
        leading: !widget.embedded
            ? const BackButton()
            : _skill != null
                ? BackButton(onPressed: _closeCategory)
                : null,
        automaticallyImplyLeading: !widget.embedded,
        actions: [
          if (!_isLoading)
            TextButton(
              onPressed: mine == null ? _openRegister : _openMine,
              child: Text(
                mine == null ? 'ลงทะเบียนเป็นช่าง' : 'ประวัติช่างของฉัน',
                // สีตัวอักษรแถบหัว (เดิมใช้สีหลัก กลืนกับแถบหัวธีมปัจจุบัน/กรมท่า)
                style: TextStyle(
                  color: context.bp.onHeader,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          IconButton(
            icon: Icon(Icons.refresh, color: context.bp.onHeader, size: 20),
            onPressed: _load,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_errorMessage!, textAlign: TextAlign.center),
                  ),
                )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      _sectionChip('หาช่าง', 0),
                      const SizedBox(width: 8),
                      _sectionChip('ประกาศจ้าง', 1),
                    ],
                  ),
                ),
                if (_section == 0) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        hintText: 'พิมพ์ปัญหาที่ให้ช่วยดูแล เช่น แอร์ไม่เย็น',
                        hintStyle: TextStyle(fontSize: 13, color: context.bp.muted),
                        prefixIcon: Icon(Icons.search, color: context.customTheme.primaryColor),
                        filled: true,
                        fillColor: context.bp.surface,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(color: context.customTheme.primaryColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(color: context.customTheme.primaryColor),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(color: context.customTheme.primaryColor, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _skill == null ? _buildHome() : _buildCategory(_skill!),
                  ),
                ] else
                  Expanded(child: ServiceJobsTab(mine: _mine)),
              ],
            ),
      ),
    );
  }

  Widget _sectionChip(String label, int section) {
    final selected = _section == section;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _section = section),
    );
  }

  Widget _buildHome() {
    final skills = TechnicianProfile.skillOptions.where(_sectionVisible).toList();
    if (skills.isEmpty) {
      return Center(
        child: Text('ไม่พบช่างที่ตรงกับคำค้น', style: TextStyle(color: context.bp.muted)),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        for (final skill in skills) ...[
          _sectionHeader(skill),
          _sampleGrid(skill),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildCategory(String skill) {
    final bp = context.bp;
    final sample = _sample;
    final profiles = _profilesFor(skill);
    final work = sample?.title ?? 'งาน$skill';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(bp.radius),
          child: _sampleCover(skill, sample),
        ),
        const SizedBox(height: 14),
        if (sample != null)
          Text('หมวดช่าง$skill', style: TextStyle(fontSize: 13, color: bp.muted)),
        Text(
          sample?.title ?? 'ช่าง$skill',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: bp.isDark ? bp.accent : bp.primary),
        ),
        const SizedBox(height: 12),
        if (profiles.isEmpty)
          _emptyCategory(skill, work)
        else
          _profileGrid(profiles, skill),
      ],
    );
  }

  /// หมวดที่ยังไม่มีช่าง: บอกทางไปต่อ (ประกาศจ้างให้ช่างมาเสนอราคา หรือกลับไปดูหมวดอื่น)
  Widget _emptyCategory(String skill, String work) {
    final bp = context.bp;
    return Container(
      key: const ValueKey('tech_empty_category'),
      padding: const EdgeInsets.all(20),
      decoration: bp.cardDecoration(),
      child: Column(
        children: [
          Icon(Icons.engineering_outlined, size: 44, color: bp.muted),
          const SizedBox(height: 10),
          Text(
            'ยังไม่มีช่างที่รับ$work',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: bp.text),
          ),
          const SizedBox(height: 6),
          Text(
            'ประกาศจ้างไว้ได้เลย ช่างที่รับงานนี้จะเห็นประกาศและเสนอราคามาให้',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: bp.muted),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const ValueKey('tech_empty_post_job'),
              onPressed: () => _postJob(skill),
              icon: const Icon(Icons.campaign_outlined),
              label: const Text('ประกาศจ้างช่าง'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _closeCategory,
              child: const Text('ดูหมวดช่างอื่น'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String skill) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'ช่าง$skill',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: context.bp.isDark ? context.bp.accent : context.bp.primary),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          onPressed: () => _openCategory(skill),
        ),
      ],
    );
  }

  Widget _sampleGrid(String skill) {
    final samples = SkillSamples.bySkill[skill] ?? const <SkillSample>[];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: samples.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 16,
        crossAxisSpacing: 12,
        mainAxisExtent: 168,
      ),
      itemBuilder: (context, index) {
        final sample = samples[index];
        return InkWell(
          onTap: () => _openCategory(skill, sample),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(context.bp.radiusSmall),
                child: _assetPhoto(skill, sample.asset, height: 132, columns: 2),
              ),
              const SizedBox(height: 8),
              Text(
                sample.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sampleCover(String skill, SkillSample? picked) {
    final samples = SkillSamples.bySkill[skill];
    final asset = picked?.asset ?? (samples == null || samples.isEmpty ? null : samples.first.asset);
    if (asset == null) return _photoSlot(skill, height: 190);
    return _assetPhoto(skill, asset, height: 190, columns: 1);
  }

  /// รูปตัวอย่างงาน: ระหว่างถอดรูปแสดงกรอบสีธีม + วงโหลด แล้วค่อยๆ ขึ้นรูป
  /// ถอดรูปตามขนาดที่แสดงจริง ([columns] = จำนวนคอลัมน์) ให้ขึ้นเร็ว ไม่เป็นช่องว่าง
  Widget _assetPhoto(String skill, String asset, {required double height, required int columns}) {
    final bp = context.bp;
    final media = MediaQuery.of(context);
    final cacheWidth = (media.size.width * media.devicePixelRatio / columns).round();
    return Image.asset(
      asset,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return Stack(
          fit: StackFit.passthrough,
          children: [
            Container(
              height: height,
              color: bp.surfaceAlt,
              alignment: Alignment.center,
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2, color: bp.isDark ? bp.accent : bp.primary),
              ),
            ),
            AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 250),
              child: child,
            ),
          ],
        );
      },
      errorBuilder: (context, error, stack) => _photoSlot(skill, height: height),
    );
  }

  Widget _profileGrid(List<TechnicianProfile> profiles, String skill) {
    if (profiles.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text('ยังไม่มีช่าง$skill', style: TextStyle(color: context.bp.muted)),
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: profiles.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 16,
        crossAxisSpacing: 12,
        mainAxisExtent: 228,
      ),
      itemBuilder: (context, index) => _profileCard(profiles[index], skill),
    );
  }

  Widget _profileCard(TechnicianProfile profile, String skill) {
    final photo = profile.portfolioPaths.isEmpty ? null : profile.portfolioPaths.first;
    final rating = _ratingOf(profile.ownerId);
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => TechnicianDetailPage(profile: profile),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(context.bp.radiusSmall),
            child: SizedBox(
              height: 132,
              child: photo == null
                  ? ColoredBox(
                      color: context.bp.surfaceAlt,
                      child: Icon(Icons.person_outline, color: context.bp.muted, size: 36),
                    )
                  : technicianImage(photo, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            profile.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 12, color: context.bp.muted),
              children: [
                const TextSpan(text: 'เริ่มต้น '),
                TextSpan(
                  text: Format.formatCurrency(profile.startingPrice),
                  style: TextStyle(
                    color: context.customTheme.primaryColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (rating == null)
            Text('ยังไม่มีรีวิว', style: TextStyle(fontSize: 12, color: context.bp.muted))
          else
            Row(
              children: [
                // สีดาวรีวิวตั้งใจคงที่ทุกธีม
                const Icon(Icons.star, size: 14, color: Color(0xFFE8A317)),
                const SizedBox(width: 2),
                Text(rating.average.toStringAsFixed(1), style: const TextStyle(fontSize: 12)),
                Text(
                  ' (${rating.count})',
                  style: TextStyle(fontSize: 12, color: context.bp.muted),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _photoSlot(String skill, {required double height}) {
    return Container(
      width: double.infinity,
      height: height,
      color: context.bp.primarySoft,
      alignment: Alignment.center,
      child: SkillIcon(skill, size: height * 0.46),
    );
  }
}

class _Rating {
  final double average;
  final int count;

  const _Rating(this.average, this.count);
}
