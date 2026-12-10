import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Text entry without the stock picker's fixed-height input layout. Keep the
/// user's font size and let the form/actions scroll above the keyboard.
class AccessibleTimePicker extends StatefulWidget {
  const AccessibleTimePicker({
    super.key,
    required this.initialTime,
    required this.helpText,
  });
  final TimeOfDay initialTime;
  final String helpText;

  @override
  State<AccessibleTimePicker> createState() => _AccessibleTimePickerState();
}

class _AccessibleTimePickerState extends State<AccessibleTimePicker> {
  final _form = GlobalKey<FormState>();
  late int _hour = widget.initialTime.hour;
  late int _minute = widget.initialTime.minute;

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    Widget field(
      String label,
      String key,
      int value,
      int maximum,
      ValueChanged<int> save,
    ) => TextFormField(
      key: ValueKey(key),
      initialValue: value.toString().padLeft(2, '0'),
      decoration: InputDecoration(labelText: label, errorMaxLines: 3),
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(2),
      ],
      validator: (raw) {
        final number = int.tryParse(raw ?? '');
        return number == null || number < 0 || number > maximum
            ? labels.invalidTimeLabel
            : null;
      },
      onSaved: (raw) => save(int.parse(raw!)),
    );
    return AlertDialog(
      scrollable: true,
      title: Text(widget.helpText),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            field(
              labels.timePickerHourLabel,
              'timeHour',
              _hour,
              23,
              (value) => _hour = value,
            ),
            const SizedBox(height: 16),
            field(
              labels.timePickerMinuteLabel,
              'timeMinute',
              _minute,
              59,
              (value) => _minute = value,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(labels.cancelButtonLabel),
        ),
        TextButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            _form.currentState!.save();
            Navigator.of(context).pop(TimeOfDay(hour: _hour, minute: _minute));
          },
          child: Text(labels.okButtonLabel),
        ),
      ],
    );
  }
}
