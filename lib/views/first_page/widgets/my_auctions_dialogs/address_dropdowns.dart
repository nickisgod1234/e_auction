// ประมูลของฉัน: เลือกจังหวัด → อำเภอ → ตำบล แบบต่อเนื่อง · แยกจากหน้าหลักใน L2
part of '../my_auctions_dialogs.dart';

class CascadeAddressDropdowns extends StatefulWidget {
  final Map<String, TextEditingController> controllers;
  final AuthService authService;

  const CascadeAddressDropdowns({
    super.key,
    required this.controllers,
    required this.authService,
  });

  @override
  State<CascadeAddressDropdowns> createState() =>
      _CascadeAddressDropdownsState();
}

class _CascadeAddressDropdownsState extends State<CascadeAddressDropdowns> {
  List<Map<String, dynamic>> addressData = [];
  Map<String, dynamic>? selectedProvince;
  Map<String, dynamic>? selectedDistrict;
  Map<String, dynamic>? selectedSubDistrict;

  String? provinceError;
  String? districtError;
  String? subDistrictError;

  @override
  void initState() {
    super.initState();
    loadAddressData();
  }

  Future<void> loadAddressData() async {
    try {
      final data = await widget.authService.getAddressData();
      if (mounted) {
        setState(() {
          addressData = data;
          // คืนค่าที่เลือกไว้จาก controllers · หาไม่เจอ (รหัสเก่าไม่อยู่ในรายการ) ให้ว่างไว้ ไม่ใส่ {} ที่ทำ dropdown พัง
          selectedProvince = _byId(addressData, widget.controllers['provinceId']!.text);
          selectedDistrict = selectedProvince == null
              ? null
              : _byId(selectedProvince!['districts'], widget.controllers['districtId']!.text);
          selectedSubDistrict = selectedDistrict == null
              ? null
              : _byId(selectedDistrict!['sub_districts'], widget.controllers['subDistrictId']!.text);
        });
      }
    } catch (e) {
      // fallback: do nothing
    }
  }

  static Map<String, dynamic>? _byId(Object? list, String id) {
    if (id.isEmpty || list is! List) return null;
    for (final item in list) {
      if (item is Map<String, dynamic> && item['id']?.toString() == id) return item;
    }
    return null;
  }

  bool validateDropdowns() {
    setState(() {
      provinceError = selectedProvince == null ? 'กรุณาเลือกจังหวัด' : null;
      districtError = selectedDistrict == null ? 'กรุณาเลือกอำเภอ/เขต' : null;
      subDistrictError =
          selectedSubDistrict == null ? 'กรุณาเลือกตำบล/แขวง' : null;
    });
    return provinceError == null &&
        districtError == null &&
        subDistrictError == null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // จังหวัด
        const SizedBox(height: 8),
        Text('จังหวัด *',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        const SizedBox(height: 4),
        DropdownButtonFormField<Map<String, dynamic>>(
          value: selectedProvince,
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.location_city, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            filled: true,
            fillColor: context.bp.bg,
            errorText: provinceError,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          hint: const Text('เลือกจังหวัด'),
          items: addressData.map((province) {
            return DropdownMenuItem<Map<String, dynamic>>(
              value: province,
              child: Text(province['name_th'] ?? ''),
            );
          }).toList(),
          onChanged: (province) {
            setState(() {
              selectedProvince = province;
              selectedDistrict = null;
              selectedSubDistrict = null;
              provinceError = null;
              districtError = null;
              subDistrictError = null;
            });
            widget.controllers['provinceId']!.text =
                province?['id']?.toString() ?? '';
            widget.controllers['districtId']!.text = '';
            widget.controllers['subDistrictId']!.text = '';
          },
        ),
        if (provinceError != null)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Text(provinceError!,
                style: TextStyle(color: Colors.red, fontSize: 12)),
          ),
        const SizedBox(height: 8),
        // อำเภอ
        if (selectedProvince != null) ...[
          Text('อำเภอ/เขต *',
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 4),
          DropdownButtonFormField<Map<String, dynamic>>(
            value: selectedDistrict,
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.location_city, size: 20),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              filled: true,
              fillColor: context.bp.bg,
              errorText: districtError,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
            hint: const Text('เลือกอำเภอ/เขต'),
            items: (selectedProvince!['districts'] as List).map((district) {
              return DropdownMenuItem<Map<String, dynamic>>(
                value: district,
                child: Text(district['name_th'] ?? ''),
              );
            }).toList(),
            onChanged: (district) {
              setState(() {
                selectedDistrict = district;
                selectedSubDistrict = null;
                districtError = null;
                subDistrictError = null;
              });
              widget.controllers['districtId']!.text =
                  district?['id']?.toString() ?? '';
              widget.controllers['subDistrictId']!.text = '';
            },
          ),
          if (districtError != null)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2),
              child: Text(districtError!,
                  style: TextStyle(color: Colors.red, fontSize: 12)),
            ),
          const SizedBox(height: 8),
        ],
        // ตำบล
        if (selectedDistrict != null) ...[
          Text('ตำบล/แขวง *',
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 4),
          DropdownButtonFormField<Map<String, dynamic>>(
            value: selectedSubDistrict,
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.location_on, size: 20),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              filled: true,
              fillColor: context.bp.bg,
              errorText: subDistrictError,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
            hint: const Text('เลือกตำบล/แขวง'),
            items:
                (selectedDistrict!['sub_districts'] as List).map((subDistrict) {
              return DropdownMenuItem<Map<String, dynamic>>(
                value: subDistrict,
                child: Text(subDistrict['name_th'] ?? ''),
              );
            }).toList(),
            onChanged: (subDistrict) {
              setState(() {
                selectedSubDistrict = subDistrict;
                subDistrictError = null;
              });
              widget.controllers['subDistrictId']!.text =
                  subDistrict?['id']?.toString() ?? '';
              final zipCode = subDistrict?['zip_code']?.toString() ?? '';
              widget.controllers['zipCode']!.text = zipCode;
              // ใส่ zipCode ลงใน postalCode ด้วย
              widget.controllers['postalCode']!.text = zipCode;
            },
          ),
          if (subDistrictError != null)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2),
              child: Text(subDistrictError!,
                  style: TextStyle(color: Colors.red, fontSize: 12)),
            ),
        
        ],
        
      ],
    );
  }
}
