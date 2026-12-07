import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

/// نافذة تقويم مطوّرة وموحّدة بديلة عن [showDatePicker].
/// تحتوي في الأعلى على 3 خانات رقمية مفصولة بشرطات ثابتة (`اليوم - الشهر - السنة`)
/// لتغيير اليوم أو الشهر أو السنة بسرعة وبشكل مستقل، مع مزامنة فورية مع التقويم.
Future<DateTime?> showSmartDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
  Locale? locale,
}) {
  final normalizedFirst = _dateOnly(firstDate);
  final normalizedLast = _dateOnly(lastDate);
  final minDate = normalizedFirst.isAfter(normalizedLast)
      ? normalizedLast
      : normalizedFirst;
  final maxDate = normalizedFirst.isAfter(normalizedLast)
      ? normalizedFirst
      : normalizedLast;
  final safeInitial = _clampDate(_dateOnly(initialDate), minDate, maxDate);

  return showDialog<DateTime>(
    context: context,
    builder: (dialogContext) {
      Widget dialog = _SmartDatePickerDialog(
        initialDate: safeInitial,
        firstDate: minDate,
        lastDate: maxDate,
        helpText: helpText,
      );

      if (locale != null) {
        dialog = Localizations.override(
          context: dialogContext,
          locale: locale,
          delegates: GlobalMaterialLocalizations.delegates,
          child: dialog,
        );
      }

      return dialog;
    },
  );
}

DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

DateTime _clampDate(DateTime dt, DateTime minDate, DateTime maxDate) {
  if (dt.isBefore(minDate)) return minDate;
  if (dt.isAfter(maxDate)) return maxDate;
  return dt;
}

enum _DateSegment { day, month, year }

/// يحوّل الأرقام العربية والفارسية إلى أرقام إنجليزية (0-9) ويسمح بالأرقام فقط،
/// مع إمكانية تقييد القيمة داخل نطاق محدد (مثل الشهر من 1 إلى 12 فقط).
class _ArabicDigitsOnlyFormatter extends TextInputFormatter {
  final int maxLength;
  final int? minValue;
  final int? maxValue;

  const _ArabicDigitsOnlyFormatter(
    this.maxLength, {
    this.minValue,
    this.maxValue,
  });

  static String normalizeDigits(String input) {
    final buffer = StringBuffer();
    for (final codeUnit in input.codeUnits) {
      if (codeUnit >= 0x30 && codeUnit <= 0x39) {
        buffer.writeCharCode(codeUnit);
      } else if (codeUnit >= 0x0660 && codeUnit <= 0x0669) {
        // الأرقام العربية الهندية ٠-٩
        buffer.writeCharCode(0x30 + (codeUnit - 0x0660));
      } else if (codeUnit >= 0x06F0 && codeUnit <= 0x06F9) {
        // الأرقام الفارسية ۰-۹
        buffer.writeCharCode(0x30 + (codeUnit - 0x06F0));
      }
    }
    return buffer.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final normalizedFull = normalizeDigits(newValue.text);
    final digits = normalizedFull.length > maxLength
        ? normalizedFull.substring(0, maxLength)
        : normalizedFull;

    if (digits.isNotEmpty && (minValue != null || maxValue != null)) {
      final parsed = int.tryParse(digits);
      if (parsed == null) return oldValue;

      // عند إدخال رقم واحد "0" نسمح به كبداية لصيغة مثل "01".."09"
      final isLeadingZeroPrefix =
          digits.length == 1 && digits == '0' && maxLength > 1;

      if (!isLeadingZeroPrefix) {
        if (maxValue != null && parsed > maxValue!) {
          return oldValue;
        }
        if (digits.length == maxLength &&
            minValue != null &&
            parsed < minValue!) {
          return oldValue;
        }
      }
    }

    // الحفاظ على موضع المؤشر بشكل طبيعي عند التعديل في منتصف الرقم
    final rawOffset =
        newValue.selection.extentOffset.clamp(0, newValue.text.length);
    final digitsBeforeCursor =
        normalizeDigits(newValue.text.substring(0, rawOffset)).length;
    final clampedOffset = digitsBeforeCursor.clamp(0, digits.length);

    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: clampedOffset),
    );
  }
}

class _SmartDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String? helpText;

  const _SmartDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.helpText,
  });

  @override
  State<_SmartDatePickerDialog> createState() => _SmartDatePickerDialogState();
}

class _SmartDatePickerDialogState extends State<_SmartDatePickerDialog> {
  static final intl.DateFormat _isoFormat = intl.DateFormat('yyyy-MM-dd');

  late DateTime _selectedDate;
  int _calendarRevision = 0;

  late final TextEditingController _dayController;
  late final TextEditingController _monthController;
  late final TextEditingController _yearController;

  late final FocusNode _dayFocus;
  late final FocusNode _monthFocus;
  late final FocusNode _yearFocus;

  bool _dayJustFocused = false;
  bool _monthJustFocused = false;
  bool _yearJustFocused = false;

  String? _errorText;
  String? _infoText;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate;

    _dayController = TextEditingController(
      text: _pad2(_selectedDate.day),
    );
    _monthController = TextEditingController(
      text: _pad2(_selectedDate.month),
    );
    _yearController = TextEditingController(
      text: _selectedDate.year.toString().padLeft(4, '0'),
    );

    _dayFocus = FocusNode()..addListener(_onDayFocusChanged);
    _monthFocus = FocusNode()..addListener(_onMonthFocusChanged);
    _yearFocus = FocusNode()..addListener(_onYearFocusChanged);
  }

  @override
  void dispose() {
    _dayFocus
      ..removeListener(_onDayFocusChanged)
      ..dispose();
    _monthFocus
      ..removeListener(_onMonthFocusChanged)
      ..dispose();
    _yearFocus
      ..removeListener(_onYearFocusChanged)
      ..dispose();

    _dayController.dispose();
    _monthController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  String _pad2(int value) => value.toString().padLeft(2, '0');

  void _selectAll(TextEditingController controller) {
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
  }

  void _onDayFocusChanged() {
    if (_dayFocus.hasFocus) {
      _dayJustFocused = true;
      _selectAll(_dayController);
    } else {
      _dayJustFocused = false;
      _normalizeSegmentOnBlur(_DateSegment.day);
    }
  }

  void _onMonthFocusChanged() {
    if (_monthFocus.hasFocus) {
      _monthJustFocused = true;
      _selectAll(_monthController);
    } else {
      _monthJustFocused = false;
      _normalizeSegmentOnBlur(_DateSegment.month);
    }
  }

  void _onYearFocusChanged() {
    if (_yearFocus.hasFocus) {
      _yearJustFocused = true;
      _selectAll(_yearController);
    } else {
      _yearJustFocused = false;
      _normalizeSegmentOnBlur(_DateSegment.year);
    }
  }

  void _handleSegmentTap(_DateSegment segment) {
    final bool shouldSelectAll;
    final TextEditingController controller;
    switch (segment) {
      case _DateSegment.day:
        shouldSelectAll = _dayJustFocused;
        _dayJustFocused = false;
        controller = _dayController;
        break;
      case _DateSegment.month:
        shouldSelectAll = _monthJustFocused;
        _monthJustFocused = false;
        controller = _monthController;
        break;
      case _DateSegment.year:
        shouldSelectAll = _yearJustFocused;
        _yearJustFocused = false;
        controller = _yearController;
        break;
    }

    if (shouldSelectAll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selectAll(controller);
      });
    }
  }

  void _normalizeSegmentOnBlur(_DateSegment segment) {
    switch (segment) {
      case _DateSegment.day:
        final val = int.tryParse(_dayController.text);
        if (val != null && val >= 1 && val <= 31) {
          final padded = _pad2(val);
          if (_dayController.text != padded) {
            _dayController.text = padded;
          }
        }
        break;
      case _DateSegment.month:
        final val = int.tryParse(_monthController.text);
        if (val != null && val >= 1 && val <= 12) {
          final padded = _pad2(val);
          if (_monthController.text != padded) {
            _monthController.text = padded;
          }
        }
        break;
      case _DateSegment.year:
        break;
    }
    _validateAndApply(source: segment, allowAutoAdvance: false, strict: false);
  }

  void _syncFieldsFromDate(DateTime date) {
    _dayController.text = _pad2(date.day);
    _monthController.text = _pad2(date.month);
    _yearController.text = date.year.toString().padLeft(4, '0');
  }

  bool _validateAndApply({
    required _DateSegment source,
    required bool allowAutoAdvance,
    required bool strict,
  }) {
    final dayText = _dayController.text.trim();
    final monthText = _monthController.text.trim();
    final yearText = _yearController.text.trim();

    if (dayText.isEmpty || monthText.isEmpty || yearText.isEmpty) {
      if (strict) {
        setState(() {
          _errorText = 'يرجى إدخال اليوم والشهر والسنة كاملة';
          _infoText = null;
        });
      } else if (_errorText != null || _infoText != null) {
        setState(() {
          _errorText = null;
          _infoText = null;
        });
      }
      return false;
    }

    final day = int.tryParse(dayText);
    final month = int.tryParse(monthText);
    final year = int.tryParse(yearText);

    if (day == null || month == null || year == null) {
      setState(() {
        _errorText = 'تاريخ غير صالح';
        _infoText = null;
      });
      return false;
    }

    // السماح بكتابة "0" كبداية لرقمين مثل "05" أو "07" أثناء التركيز بدون إظهار خطأ مبكر
    if (!strict &&
        ((source == _DateSegment.month && monthText == '0' && _monthFocus.hasFocus) ||
            (source == _DateSegment.day && dayText == '0' && _dayFocus.hasFocus))) {
      if (_errorText != null || _infoText != null) {
        setState(() {
          _errorText = null;
          _infoText = null;
        });
      }
      return false;
    }

    if (month < 1 || month > 12) {
      setState(() {
        _errorText = 'الشهر يجب أن يكون بين 1 و 12';
        _infoText = null;
      });
      return false;
    }

    if (yearText.length < 4) {
      if (strict) {
        setState(() {
          _errorText = 'يرجى إدخال السنة من 4 أرقام (مثال: 2026)';
          _infoText = null;
        });
      } else if (_errorText != null || _infoText != null) {
        setState(() {
          _errorText = null;
          _infoText = null;
        });
      }
      return false;
    }

    if (year < widget.firstDate.year || year > widget.lastDate.year) {
      setState(() {
        _errorText =
            'السنة يجب أن تكون بين ${widget.firstDate.year} و ${widget.lastDate.year}';
        _infoText = null;
      });
      return false;
    }

    final maxDaysInMonth = DateUtils.getDaysInMonth(year, month);
    int effectiveDay = day;
    String? nextInfo;

    if (day < 1) {
      setState(() {
        _errorText = 'اليوم يجب أن يكون بين 1 و $maxDaysInMonth';
        _infoText = null;
      });
      return false;
    }

    if (day > maxDaysInMonth) {
      if (source == _DateSegment.month || source == _DateSegment.year) {
        // تصحيح اليوم تلقائياً لآخر يوم في الشهر (مثلاً 31 فبراير -> 28)
        effectiveDay = maxDaysInMonth;
        _dayController.text = _pad2(effectiveDay);
        nextInfo = 'تم ضبط اليوم تلقائياً إلى $effectiveDay (آخر يوم في الشهر)';
      } else {
        setState(() {
          _errorText = 'اليوم يجب أن يكون بين 1 و $maxDaysInMonth لهذا الشهر';
          _infoText = null;
        });
        return false;
      }
    }

    final candidate = DateTime(year, month, effectiveDay);
    if (candidate.isBefore(widget.firstDate) ||
        candidate.isAfter(widget.lastDate)) {
      setState(() {
        _errorText =
            'التاريخ يجب أن يكون بين ${_isoFormat.format(widget.firstDate)} و ${_isoFormat.format(widget.lastDate)}';
        _infoText = null;
      });
      return false;
    }

    setState(() {
      _errorText = null;
      _infoText = nextInfo;
      if (_selectedDate != candidate) {
        _selectedDate = candidate;
        _calendarRevision++;
      }
    });

    if (allowAutoAdvance) {
      if (source == _DateSegment.day && dayText.length == 2) {
        _monthFocus.requestFocus();
      } else if (source == _DateSegment.month && monthText.length == 2) {
        _yearFocus.requestFocus();
      }
    }

    return true;
  }

  void _onCalendarDateChanged(DateTime picked) {
    final normalized = _dateOnly(picked);
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedDate = normalized;
      _errorText = null;
      _infoText = null;
      _syncFieldsFromDate(normalized);
    });
  }

  void _selectToday() {
    final today = _dateOnly(DateTime.now());
    if (today.isBefore(widget.firstDate) || today.isAfter(widget.lastDate)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedDate = today;
      _calendarRevision++;
      _errorText = null;
      _infoText = null;
      _syncFieldsFromDate(today);
    });
  }

  void _confirmSelection() {
    final ok = _validateAndApply(
      source: _DateSegment.year,
      allowAutoAdvance: false,
      strict: true,
    );
    if (!ok) return;
    Navigator.of(context).pop(_selectedDate);
  }

  bool get _isTodayInRange {
    final today = _dateOnly(DateTime.now());
    return !today.isBefore(widget.firstDate) &&
        !today.isAfter(widget.lastDate);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // الترويسة العلوية
              Container(
                color: primaryColor,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month,
                        color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.helpText ?? 'اختر التاريخ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _isoFormat.format(_selectedDate),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // شريط الإدخال اليدوي السريع: اليوم - الشهر - السنة
              Container(
                color: Colors.grey.shade50,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text(
                            'اليوم',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                        SizedBox(width: 22),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'الشهر',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                        SizedBox(width: 22),
                        Expanded(
                          flex: 3,
                          child: Text(
                            'السنة',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 2,
                          child: _buildSegmentBox(
                            segment: _DateSegment.day,
                            controller: _dayController,
                            focusNode: _dayFocus,
                            maxLength: 2,
                            hint: 'DD',
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) => _monthFocus.requestFocus(),
                          ),
                        ),
                        _buildFixedDash(),
                        Expanded(
                          flex: 2,
                          child: _buildSegmentBox(
                            segment: _DateSegment.month,
                            controller: _monthController,
                            focusNode: _monthFocus,
                            maxLength: 2,
                            minValue: 1,
                            maxValue: 12,
                            hint: 'MM',
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) => _yearFocus.requestFocus(),
                          ),
                        ),
                        _buildFixedDash(),
                        Expanded(
                          flex: 3,
                          child: _buildSegmentBox(
                            segment: _DateSegment.year,
                            controller: _yearController,
                            focusNode: _yearFocus,
                            maxLength: 4,
                            hint: 'YYYY',
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _confirmSelection(),
                          ),
                        ),
                      ],
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _errorText!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else if (_infoText != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _infoText!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: primaryColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const Divider(height: 1),

              // التقويم التفاعلي المتزامن
              SizedBox(
                height: 295,
                child: CalendarDatePicker(
                  key: ValueKey(
                    'smart_cal_${_selectedDate.year}_${_selectedDate.month}_$_calendarRevision',
                  ),
                  initialDate: _selectedDate,
                  firstDate: widget.firstDate,
                  lastDate: widget.lastDate,
                  onDateChanged: _onCalendarDateChanged,
                ),
              ),

              const Divider(height: 1),

              // أزرار التحكم السفلية
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    if (_isTodayInRange)
                      TextButton.icon(
                        onPressed: _selectToday,
                        icon: const Icon(Icons.today, size: 18),
                        label: const Text('اليوم'),
                      ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(null),
                      child: const Text('إلغاء'),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton(
                      onPressed: _errorText == null ? _confirmSelection : null,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text('موافق'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFixedDash() {
    return const SizedBox(
      width: 22,
      child: Text(
        '-',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.black54,
        ),
      ),
    );
  }

  Widget _buildSegmentBox({
    required _DateSegment segment,
    required TextEditingController controller,
    required FocusNode focusNode,
    required int maxLength,
    int? minValue,
    int? maxValue,
    required String hint,
    required TextInputAction textInputAction,
    required ValueChanged<String> onSubmitted,
  }) {
    final hasError = _errorText != null;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: TextInputType.number,
        textInputAction: textInputAction,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.0,
        ),
        inputFormatters: [
          _ArabicDigitsOnlyFormatter(
            maxLength,
            minValue: minValue,
            maxValue: maxValue,
          ),
        ],
        onTap: () => _handleSegmentTap(segment),
        onChanged: (_) => _validateAndApply(
          source: segment,
          allowAutoAdvance: true,
          strict: false,
        ),
        onSubmitted: onSubmitted,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            color: Colors.grey.shade400,
            fontSize: 14,
            fontWeight: FontWeight.normal,
          ),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: hasError ? Colors.red.shade400 : Colors.grey.shade400,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: hasError ? Colors.red.shade400 : Colors.grey.shade400,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: hasError
                  ? Colors.red.shade600
                  : Theme.of(context).colorScheme.primary,
              width: 1.8,
            ),
          ),
        ),
      ),
    );
  }
}
