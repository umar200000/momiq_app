import 'package:flutter/material.dart';

/// Large-text date input with natural height, localized parsing and bounds.
class AccessibleDatePicker extends StatefulWidget {
  const AccessibleDatePicker({
    super.key,
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  @override
  State<AccessibleDatePicker> createState() => _AccessibleDatePickerState();
}

class _AccessibleDatePickerState extends State<AccessibleDatePicker> {
  final _form = GlobalKey<FormState>();
  DateTime? _date;
  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(labels.datePickerHelpText),
      content: Form(
        key: _form,
        child: InputDatePickerFormField(
          initialDate: widget.initialDate,
          firstDate: widget.firstDate,
          lastDate: widget.lastDate,
          onDateSaved: (date) => _date = date,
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
            Navigator.of(context).pop(_date);
          },
          child: Text(labels.okButtonLabel),
        ),
      ],
    );
  }
}
