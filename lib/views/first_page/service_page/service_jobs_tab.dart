import 'package:e_auction/models/service_job.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/models/technician_profile.dart';
import 'package:e_auction/services/service_job_store.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:e_auction/views/first_page/service_page/service_job_detail_page.dart';
import 'package:e_auction/views/first_page/service_page/service_job_form_page.dart';
import 'package:flutter/material.dart';

class ServiceJobsTab extends StatefulWidget {
  final TechnicianProfile? mine;

  const ServiceJobsTab({super.key, this.mine});

  @override
  State<ServiceJobsTab> createState() => _ServiceJobsTabState();
}

class _ServiceJobsTabState extends State<ServiceJobsTab> {
  List<ServiceJob> _jobs = [];
  String? _ownerId;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    final ownerId = await UserDataManager.getID();
    try {
      final jobs = await ServiceJobStore.loadJobs();
      if (!mounted) return;
      setState(() {
        _ownerId = ownerId;
        _jobs = jobs;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  List<ServiceJob> get _mine =>
      _jobs.where((job) => job.ownerId == _ownerId).toList();

  List<ServiceJob> get _openForMe {
    final mine = widget.mine;
    if (mine == null || mine.status != 1) return [];
    return _jobs.where((job) {
      return job.isOpen &&
          job.ownerId != mine.ownerId &&
          mine.skills.contains(job.skill);
    }).toList();
  }

  Future<void> _create() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => const ServiceJobFormPage()),
    );
    if (saved == true) _load();
  }

  Future<void> _open(ServiceJob job) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ServiceJobDetailPage(job: job, mine: widget.mine),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_errorMessage!, textAlign: TextAlign.center),
        ),
      );
    }
    final mineJobs = _mine;
    final openJobs = _openForMe;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        FilledButton.icon(
          onPressed: _create,
          style: FilledButton.styleFrom(
            backgroundColor: context.customTheme.primaryColor,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
          ),
          icon: const Icon(Icons.add),
          label: const Text('ประกาศจ้างช่าง'),
        ),
        const SizedBox(height: 16),
        const Text('ประกาศของฉัน', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        if (mineJobs.isEmpty)
          Text(
            'ยังไม่มีประกาศ',
            style: TextStyle(color: context.bp.muted),
          ),
        for (final job in mineJobs) _card(job),
        const SizedBox(height: 16),
        const Text(
          'งานที่เสนอราคาได้',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        if (widget.mine == null || widget.mine!.status != 1)
          Text(
            'ช่างที่ผ่านการตรวจแล้วจะเห็นงานที่ตรงทักษะที่นี่',
            style: TextStyle(color: context.bp.muted),
          )
        else if (openJobs.isEmpty)
          Text(
            'ยังไม่มีงานที่ตรงทักษะ',
            style: TextStyle(color: context.bp.muted),
          ),
        for (final job in openJobs) _card(job),
      ],
    );
  }

  Widget _card(ServiceJob job) {
    final budget = job.budget;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: context.bp.surface,
        borderRadius: BorderRadius.circular(8),
        child: ListTile(
          title: Text(job.title),
          subtitle: Text(
            '${job.skill} · ${job.area}\n${job.statusLabel}'
            '${budget == null ? '' : ' · งบ ${Format.formatCurrency(budget)}'}',
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _open(job),
        ),
      ),
    );
  }
}
