import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:e_auction/theme/bid_palette.dart';

class PromotionPolicyPage extends StatelessWidget {
  const PromotionPolicyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'โปรโมชั่นนโยบาย',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: context.bp.onHeader,
          ),
        ),
        elevation: 0,
        leading: const BackButton(),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Section
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              // หัวโปรโมชันใช้สีปุ่มหลักของธีม (ไล่สีถ้าธีมมี) ตัวอักษรสีบนปุ่มหลัก
              decoration: context.bp.buttonDecoration().copyWith(
                borderRadius: BorderRadius.circular(context.bp.radius),
                boxShadow: context.bp.shadow,
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.local_offer,
                    size: 60,
                    color: context.bp.onPrimary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'โปรโมชั่นพิเศษ!',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: context.bp.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ลดค่าธรรมเนียมเหลือเพียง 2%',
                    style: TextStyle(
                      fontSize: 18,
                      color: context.bp.onPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Policy Details
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: context.bp.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.bp.line),
                boxShadow: [
                  BoxShadow(
                    color: context.bp.faint.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.policy,
                        color: context.bp.primary,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'รายละเอียดนโยบาย',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  // Policy Points
                  _buildPolicyPoint(
                    icon: Icons.check_circle,
                    title: 'ค่าธรรมเนียมพิเศษ',
                    description: 'คิดเพียง 2% จากยอดการชนะประมูล',
                    color: context.bp.ok,
                  ),
                  
                  _buildPolicyPoint(
                    icon: Icons.savings,
                    title: 'ประหยัดค่าใช้จ่าย',
                    description: 'ลดลงจากค่าธรรมเนียมปกติ',
                    color: context.bp.warn,
                  ),
                  
                  _buildPolicyPoint(
                    icon: Icons.verified,
                    title: 'ไม่มีค่าใช้จ่ายแอบแฝง',
                    description: 'ไม่มีค่าธรรมเนียมเพิ่มเติมอื่นๆ',
                    color: context.bp.primary,
                  ),
                  
                  _buildPolicyPoint(
                    icon: Icons.schedule,
                    title: 'มีผลทันที',
                    description: 'ใช้ได้ทันทีเมื่อสร้างประมูลใหม่',
                    color: context.bp.accent,
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // How it works
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: context.bp.warnBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.how_to_reg,
                        color: context.bp.warn,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'วิธีการใช้งาน',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  _buildStep(
                    number: '1',
                    title: 'สร้างประมูลใหม่',
                    description: 'เลือกประเภทสินค้าและกรอกข้อมูล',
                  ),
                  
                  _buildStep(
                    number: '2',
                    title: 'รอการประมูล',
                    description: 'ผู้ใช้สามารถประมูลสินค้าของคุณได้',
                  ),
                  
                  _buildStep(
                    number: '3',
                    title: 'จ่ายค่าธรรมเนียม 2%',
                    description: 'เมื่อประมูลสำเร็จ จ่ายเพียง 2% จากยอดชนะ',
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Example Section
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: context.bp.okBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.bp.ok.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.calculate,
                        color: context.bp.ok,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'ตัวอย่างการคำนวณ',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.bp.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.bp.ok.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('ยอดชนะประมูล:'),
                            const Text(
                              '฿10,000',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('ค่าธรรมเนียม (2%):'),
                            Text(
                              '฿200',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: context.bp.ok,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'ยอดที่ได้รับ:',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              '฿9,800',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                color: context.bp.ok,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 32),
            
            // Action Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.bp.primary,
                  foregroundColor: context.bp.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 3,
                ),
                child: const Text(
                  'เข้าใจแล้ว - กลับไปสร้างประมูล',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildPolicyPoint({
    required IconData icon,
    required String title,
    required String description,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 14,
                    color: activePalette.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep({
    required String number,
    required String title,
    required String description,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: activePalette.primary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Center(
              child: Text(
                number,
                style: TextStyle(
                  color: activePalette.onPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 14,
                    color: activePalette.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
