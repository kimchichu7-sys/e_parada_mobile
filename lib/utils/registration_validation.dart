class RegistrationValidation {
  static const motorcycleType = 'Motorcycle';
  static const legacyMotorcycleType = 'Motorcycle/E-bicycle';

  static bool isMotorcycle(String vehicleType) =>
      vehicleType == motorcycleType || vehicleType == legacyMotorcycleType;

  static const blockedEmailDomains = <String>{
    'mailinator.com',
    'guerrillamail.com',
    '10minutemail.com',
    'tempmail.com',
    'temp-mail.org',
    'yopmail.com',
  };

  static String? name(String? value) {
    final name = value?.trim() ?? '';
    if (name.length < 2 ||
        !RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿÑñ]").hasMatch(name) ||
        !RegExp(r"^[A-Za-zÀ-ÖØ-öø-ÿÑñ .'-]+$").hasMatch(name)) {
      return 'Enter your real name using letters, spaces, apostrophes, periods, or hyphens only.';
    }
    return null;
  }

  static String? email(String? value) {
    final email = value?.trim().toLowerCase() ?? '';
    if (email.isEmpty) {
      return 'Enter a complete email address such as name@gmail.com.';
    }

    final parts = email.split('@');
    if (parts.length != 2) {
      return 'Enter a real email address with a valid domain, such as name@gmail.com.';
    }

    final localPart = parts[0];
    final domain = parts[1];

    if (localPart.length < 2 ||
        localPart.contains('..') ||
        !RegExp(r"^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+$").hasMatch(localPart) ||
        !RegExp(r"^(?=.{4,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$")
            .hasMatch(domain)) {
      return 'Enter a real email address with a valid domain, such as name@gmail.com.';
    }

    if (blockedEmailDomains.contains(domain)) {
      return 'Temporary or disposable email addresses are not allowed.';
    }

    return null;
  }

  static String? plate(String? value, String vehicleType) {
    if (RegExp(r'[^A-Za-z0-9 -]').hasMatch(value ?? '')) {
      return plateHint(vehicleType);
    }

    final normalized = normalizePlate(value ?? '', vehicleType);
    final valid = isMotorcycle(vehicleType)
        ? RegExp(
            r'^(?:'
            r'[A-Z] \d{3} [A-Z]{2}|'
            r'[A-Z]{2} \d{3} [A-Z]|'
            r'\d [A-Z]{3} \d{2}|'
            r'[A-Z] \d{4} [A-Z]|'
            r'[A-Z] \d[A-Z] \d{3}|'
            r'[A-Z] \d{2}[A-Z] \d{2}|'
            r'\d{2}[A-Z]{2}\d[A-Z]|'
            r'[A-Z]{2}\d[A-Z]\d{2}|'
            r'\d[A-Z]\d[A-Z]{2}\d|'
            r'[A-Z]\d[A-Z]\d[A-Z]\d|'
            r'[A-Z]\d{2}[A-Z]\d[A-Z]|'
            r'\d[A-Z]{2}\d{2}[A-Z]|'
            r'[A-Z]\d[A-Z]\d{2}[A-Z]|'
            r'[A-Z]{2}\d{2}[A-Z]\d|'
            r'\d[A-Z]{2}\d[A-Z]\d|'
            r'[A-Z]\d{2}[A-Z]{2}\d|'
            r'\d[A-Z]\d[A-Z]\d[A-Z]|'
            r'[A-Z]\d{3}[A-Z]\d|'
            r'\d{2}[A-Z]{3}\d|'
            r'[A-Z]\d[A-Z]{2}\d{2}'
            r')$',
          ).hasMatch(normalized)
        : RegExp(r'^[A-Z]{3} \d{3,4}$').hasMatch(normalized);

    return valid ? null : plateHint(vehicleType);
  }

  static String plateHint(String vehicleType) {
    return isMotorcycle(vehicleType)
        ? 'Use a valid LTO motorcycle plate format, such as 1ABC23, 12AB3C, AB1C23, A1B2C3, A1B234, A 123 BC, or A 1234 C.'
        : 'Use three letters and three or four digits, for example ABC 1234 or ABC 123.';
  }

  static const Map<String, String> _ocrDigitMap = <String, String>{
    'O': '0',
    'Q': '0',
    'D': '0',
    'I': '1',
    'L': '1',
    'Z': '2',
    'S': '5',
    'G': '6',
    'T': '7',
    'B': '8',
  };

  static const Map<String, String> _ocrLetterMap = <String, String>{
    '0': 'O',
    '1': 'I',
    '2': 'Z',
    '4': 'A',
    '5': 'S',
    '6': 'G',
    '7': 'Z',
    '8': 'B',
  };

  static String _toDigit(String ch) => _ocrDigitMap[ch] ?? ch;
  static String _toLetter(String ch) => _ocrLetterMap[ch] ?? ch;

  static String disambiguateOcrPlate(String value, String vehicleType) {
    var s = value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (s.isEmpty) return '';

    if ((s.length == 7 || s.length == 8 || s.length == 11) &&
        const {'I', '1', '4', '8', 'B'}.contains(s[0]) &&
        RegExp(r'^[A-Z]{2}').hasMatch(s.substring(1, 3))) {
      final rem = s.substring(1);
      if (rem.length == 10 && RegExp(r'^[A-Z]{2}').hasMatch(rem)) {
        s = rem;
      } else if (rem.length == 7 &&
          RegExp(r'^[A-Z]{3}').hasMatch(rem) &&
          RegExp(r'[A-Z]{3}$').hasMatch(rem)) {
        s = rem;
      } else if (rem.length == 6 && isMotorcycle(vehicleType)) {
        s = rem;
      }
    }

    if (s.length == 10) {
      final chars = s.split('');
      chars[0] = _toLetter(chars[0]);
      chars[1] = _toLetter(chars[1]);
      if (chars[0] == 'W' && chars[1] == 'H') {
        chars[0] = 'M';
      }
      chars[2] = _toDigit(chars[2]);
      chars[3] = chars[0] == 'D' && chars[1] == 'L'
          ? _toLetter(chars[3])
          : _toDigit(chars[3]);
      chars[4] = _toLetter(chars[4]);
      chars[5] = _toLetter(chars[5]);
      for (int i = 6; i < 10; i++) {
        chars[i] = _toDigit(chars[i]);
      }
      return chars.join();
    }

    if (isMotorcycle(vehicleType) && s.length == 6) {
      final chars = s.split('');
      if (chars[0] == '0') {
        chars[0] = 'D';
      } else if (!RegExp(r'[A-Z]').hasMatch(chars[0])) {
        chars[0] = _toLetter(chars[0]);
      }
      if (RegExp(r'[A-Z]').hasMatch(chars[5])) {
        for (int i = 1; i < 5; i++) {
          chars[i] = _toDigit(chars[i]);
        }
        return chars.join();
      }
      if (RegExp(r'\d').hasMatch(chars[1]) &&
          RegExp(r'[A-Z]').hasMatch(chars[2])) {
        for (int i = 3; i < 6; i++) {
          chars[i] = _toDigit(chars[i]);
        }
        return chars.join();
      }
      return chars.join();
    }

    if (!isMotorcycle(vehicleType) && (s.length == 6 || s.length == 7)) {
      int alphaCount = 0;
      int digitCount = 0;
      for (int i = 0; i < 3; i++) {
        if (RegExp(r'[A-Z]').hasMatch(s[i])) alphaCount++;
      }
      for (int i = 3; i < s.length; i++) {
        if (RegExp(r'\d').hasMatch(s[i])) digitCount++;
      }
      if (alphaCount >= 2 && digitCount >= (s.length - 4)) {
        final chars = s.split('');
        for (int i = 0; i < 3; i++) {
          chars[i] = _toLetter(chars[i]);
        }
        for (int i = 3; i < s.length; i++) {
          chars[i] = _toDigit(chars[i]);
        }
        return chars.join();
      }
    }

    return s;
  }

  static String normalizePlate(String value, String vehicleType) {
    final rawCompact = value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final compact = RegExp(r'^([A-Z]{3})(\d{3,4})$').hasMatch(rawCompact)
        ? rawCompact
        : disambiguateOcrPlate(rawCompact, vehicleType);

    if (isMotorcycle(vehicleType)) {
      final formattedPatterns = <(RegExp, String Function(Match))>[
        (
          RegExp(r'^([A-Z])(\d{3})([A-Z]{2})$'),
          (m) => '${m[1]} ${m[2]} ${m[3]}',
        ),
        (
          RegExp(r'^([A-Z]{2})(\d{3})([A-Z])$'),
          (m) => '${m[1]} ${m[2]} ${m[3]}',
        ),
        (RegExp(r'^(\d)([A-Z]{3})(\d{2})$'), (m) => '${m[1]} ${m[2]} ${m[3]}'),
        (RegExp(r'^([A-Z])(\d{4})([A-Z])$'), (m) => '${m[1]} ${m[2]} ${m[3]}'),
        (
          RegExp(r'^([A-Z])(\d[A-Z])(\d{3})$'),
          (m) => '${m[1]} ${m[2]} ${m[3]}',
        ),
        (
          RegExp(r'^([A-Z])(\d{2}[A-Z])(\d{2})$'),
          (m) => '${m[1]} ${m[2]} ${m[3]}',
        ),
      ];
      for (final format in formattedPatterns) {
        final match = format.$1.firstMatch(compact);
        if (match != null) return format.$2(match);
      }

      final compactMotorcyclePatterns = <RegExp>[
        RegExp(r'^\d{2}[A-Z]{2}\d[A-Z]$'),
        RegExp(r'^[A-Z]{2}\d[A-Z]\d{2}$'),
        RegExp(r'^\d[A-Z]\d[A-Z]{2}\d$'),
        RegExp(r'^[A-Z]\d[A-Z]\d[A-Z]\d$'),
        RegExp(r'^[A-Z]\d{2}[A-Z]\d[A-Z]$'),
        RegExp(r'^\d[A-Z]{2}\d{2}[A-Z]$'),
        RegExp(r'^[A-Z]\d[A-Z]\d{2}[A-Z]$'),
        RegExp(r'^[A-Z]{2}\d{2}[A-Z]\d$'),
        RegExp(r'^\d[A-Z]{2}\d[A-Z]\d$'),
        RegExp(r'^[A-Z]\d{2}[A-Z]{2}\d$'),
        RegExp(r'^\d[A-Z]\d[A-Z]\d[A-Z]$'),
        RegExp(r'^[A-Z]\d{3}[A-Z]\d$'),
        RegExp(r'^\d{2}[A-Z]{3}\d$'),
        RegExp(r'^[A-Z]\d[A-Z]{2}\d{2}$'),
      ];
      for (final pattern in compactMotorcyclePatterns) {
        if (pattern.hasMatch(compact)) return compact;
      }
    } else {
      final match = RegExp(r'^([A-Z]{3})(\d{3,4})$').firstMatch(compact);
      if (match != null) return '${match[1]} ${match[2]}';
    }

    return value.toUpperCase().trim().replaceAll(RegExp(r'\s+'), ' ');
  }
}
