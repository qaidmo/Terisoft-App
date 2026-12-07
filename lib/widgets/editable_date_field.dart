import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// حقل تاريخ يدعم التعديل اليدوي السريع والاختيار من التقويم معاً.
/// يقبل صيغة `yyyy-MM-dd` أو `dd/MM/yyyy` أو `dd-MM-yyyy` أو 8 أرقام متصلة.
class EditableDateField extends StatefulWidget {
  final String label;
  final DateTime initialDate;
  final ValueChanged<DateTime> onDateChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final EdgeInsetsGeometry? contentPadding;

  const EditableDateField({
    super.key,
    required this.label,
    required this.initialDate,
    required this.onDateChanged,
    this.firstDate,
    this.lastDate,
    this.contentPadding,
  });

  @override
  State<EditableDateField> createState() => _EditableDateFieldState();
}

class _EditableDateFieldState extends State<EditableDateField> {
  static final DateFormat _displayFormat = DateFormat('yyyy-MM-dd');

  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  String? _errorText;

  DateTime get _minDate => widget.firstDate ?? DateTime(2000);
  DateTime get _maxDate => widget.lastDate ?? DateTime(2101);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: _displayFormat.format(widget.initialDate),
    );
    _focusNode = FocusNode()..addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant EditableDateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isSameDay(oldWidget.initialDate, widget.initialDate) &&
        !_focusNode.hasFocus) {
      _controller.text = _displayFormat.format(widget.initialDate);
      _errorText = null;
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _onFocusChange() {
    if (_focusNode.hasFocus) return;
    final parsed = _tryParseFlexibleDate(_controller.text);
    if (parsed != null && _isWithinBounds(parsed)) {
      final formatted = _displayFormat.format(parsed);
      if (_controller.text != formatted) {
        _controller.text = formatted;
      }
      if (!_isSameDay(parsed, widget.initialDate)) {
        widget.onDateChanged(parsed);
      }
      if (_errorText != null) {
        setState(() => _errorText = null);
      }
    } else {
      // إرجاع آخر تاريخ صحيح إذا ترك المستخدم نصاً غير مكتمل أو خاطئ
      _controller.text = _displayFormat.format(widget.initialDate);
      if (_errorText != null) {
        setState(() => _errorText = null);
      }
    }
  }

  bool _isWithinBounds(DateTime dt) {
    final d = DateTime(dt.year, dt.month, dt.day);
    final min = DateTime(_minDate.year, _minDate.month, _minDate.day);
    final max = DateTime(_maxDate.year, _maxDate.month, _maxDate.day);
    return !d.isBefore(min) && !d.isAfter(max);
  }

  /// تحليل مرن يدعم:
  /// - yyyy-MM-dd أو yyyy/MM/dd
  /// - dd/MM/yyyy أو dd-MM-yyyy
  /// - 8 أرقام متصلة (yyyyMMdd أو ddMMyyyy)
  DateTime? _tryParseFlexibleDate(String input) {
    final text = input.trim();
    if (text.isEmpty) return null;

    if (RegExp(r'^\d{8}$').hasMatch(text)) {
      final firstFour = int.parse(text.substring(0, 4));
      if (firstFour >= 1900 && firstFour <= 2200) {
        return _buildStrictDate(
          firstFour,
          int.parse(text.substring(4, 6)),
          int.parse(text.substring(6, 8)),
        );
      }
      return _buildStrictDate(
        int.parse(text.substring(4, 8)),
        int.parse(text.substring(2, 4)),
        int.parse(text.substring(0, 2)),
      );
    }

    final parts = text.split(RegExp(r'[-/]'));
    if (parts.length == 3) {
      final p0 = int.tryParse(parts[0]);
      final p1 = int.tryParse(parts[1]);
      final p2 = int.tryParse(parts[2]);
      if (p0 == null || p1 == null || p2 == null) return null;

      if (parts[0].length == 4) {
        return _buildStrictDate(p0, p1, p2);
      }
      if (parts[2].length == 4) {
        return _buildStrictDate(p2, p1, p0);
      }
    }
    return null;
  }

  DateTime? _buildStrictDate(int year, int month, int day) {
    if (year < 1900 || year > 2200 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final dt = DateTime(year, month, day);
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }

  void _onChanged(String value) {
    final trimmed = value.trim();
    if (trimmed.length < 8) {
      if (_errorText != null) setState(() => _errorText = null);
      return;
    }

    final parsed = _tryParseFlexibleDate(trimmed);
    if (parsed != null && _isWithinBounds(parsed)) {
      if (_errorText != null) setState(() => _errorText = null);
      if (!_isSameDay(parsed, widget.initialDate)) {
        widget.onDateChanged(parsed);
      }
    } else if (trimmed.length >= 10) {
      setState(() => _errorText = 'تاريخ غير صالح');
    }
  }

  Future<void> _openCalendar() async {
    final current = _tryParseFlexibleDate(_controller.text);
    final safeInitial = (current != null && _isWithinBounds(current))
        ? current
        : widget.initialDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: _minDate,
      lastDate: _maxDate,
    );

    if (picked != null) {
      _controller.text = _displayFormat.format(picked);
      if (_errorText != null) setState(() => _errorText = null);
      if (!_isSameDay(picked, widget.initialDate)) {
        widget.onDateChanged(picked);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      focusNode: _focusNode,
      keyboardType: TextInputType.datetime,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9\-/]')),
        LengthLimitingTextInputFormatter(10),
      ],
      onChanged: _onChanged,
      onFieldSubmitted: (_) => _focusNode.unfocus(),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: 'yyyy-MM-dd',
        errorText: _errorText,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: widget.contentPadding ??
            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        suffixIcon: IconButton(
          icon: const Icon(Icons.calendar_today, size: 19),
          tooltip: 'اختيار من التقويم',
          onPressed: _openCalendar,
        ),
      ),
    );
  }
}
