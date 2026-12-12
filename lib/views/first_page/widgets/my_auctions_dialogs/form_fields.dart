// ประมูลของฉัน: ช่องกรอกและแถวข้อมูลที่ใช้ร่วมใน dialog ผู้ชนะ · แยกจากหน้าหลักใน L2
part of '../my_auctions_dialogs.dart';

class PhoneNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    String digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    String formatted = '';
    for (int i = 0; i < digits.length && i < 10; i++) {
      if (i == 3 || i == 6) formatted += '-';
      formatted += digits[i];
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class FormFieldWidget extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String hint;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool requiredField;
  final bool isEmail;
  final bool isPhone;
  final bool readOnly;

  const FormFieldWidget({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    required this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.requiredField = true,
    this.isEmail = false,
    this.isPhone = false,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: context.bp.text,
          ),
        ),
        SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          inputFormatters: isPhone
              ? [FilteringTextInputFormatter.digitsOnly, PhoneNumberFormatter()]
              : null,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: context.bp.muted),
            prefixIcon: Icon(icon, size: 20, color: context.bp.muted),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.bp.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.bp.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.black, width: 2),
            ),
            filled: true,
            fillColor: context.bp.bg,
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
          validator: (value) {
            if (requiredField && (value == null || value.trim().isEmpty)) {
              return 'กรุณากรอก${label.replaceAll("*", "").trim()}';
            }
            if (isEmail && value != null && value.trim().isNotEmpty) {
              final emailValidator = EmailSubmitRegexValidator();
              if (!emailValidator.isValid(value.trim())) {
                return 'รูปแบบอีเมลไม่ถูกต้อง';
              }
            }
            if (isPhone && value != null && value.trim().isNotEmpty) {
              final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
              if (digits.length != 10) {
                return 'กรุณากรอกเบอร์โทร 10 หลัก';
              }
            }
            return null;
          },
          readOnly: readOnly,
        ),
      ],
    );
  }
}

class InfoRowWidget extends StatelessWidget {
  final String label;
  final String value;
  final bool isHighlight;
  final bool isMonospace;

  const InfoRowWidget({
    super.key,
    required this.label,
    required this.value,
    this.isHighlight = false,
    this.isMonospace = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 80,
          child: Text(
            '$label:',
            style: TextStyle(
              fontSize: 14,
              color: context.bp.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isHighlight ? FontWeight.w600 : FontWeight.normal,
              color: isHighlight ? Colors.green[700] : context.bp.text,
              fontFamily: isMonospace ? 'monospace' : null,
            ),
          ),
        ),
      ],
    );
  }
}

class ContactRowWidget extends StatelessWidget {
  final IconData icon;
  final String contact;

  const ContactRowWidget({
    super.key,
    required this.icon,
    required this.contact,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 14, color: Colors.white),
        ),
        SizedBox(width: 12),
        Text(
          contact,
          style: TextStyle(
            fontSize: 14,
            color: context.bp.text,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
