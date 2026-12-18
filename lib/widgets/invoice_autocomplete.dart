import 'package:flutter/material.dart';

import '../db/invoice_history.dart';
import 'invoice_fields.dart';

class InvoiceAutocomplete extends StatefulWidget {
  const InvoiceAutocomplete({
    super.key,
    required this.field,
    required this.controller,
    this.validator,
    this.onReceiverSelected,
  });

  final InvoiceHistoryField field;
  final TextEditingController controller;
  final FormFieldValidator<String>? validator;
  final ValueChanged<ReceiverDetails>? onReceiverSelected;

  @override
  State<InvoiceAutocomplete> createState() => _InvoiceAutocompleteState();
}

class _InvoiceAutocompleteState extends State<InvoiceAutocomplete> {
  final _focus = FocusNode();
  // Each field loads once on first use and is discarded with the draft.
  Future<List<InvoiceSuggestion>>? _history;

  Future<Iterable<InvoiceSuggestion>> _matches(TextEditingValue input) async {
    final prefix = widget.field.normalize(input.text);
    if (prefix.isEmpty) return const [];
    try {
      final options = await (_history ??= widget.field.load());
      return options.where((option) => option.key.startsWith(prefix)).toList();
    } catch (error) {
      // A history lookup should never prevent manual entry.
      _history = null;
      debugPrint('Invoice history unavailable: ${error.runtimeType}');
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) => Autocomplete<InvoiceSuggestion>(
    textEditingController: widget.controller,
    focusNode: _focus,
    displayStringForOption: (option) => option.value,
    optionsBuilder: _matches,
    onSelected: (option) {
      final details = option.receiver;
      if (details != null) widget.onReceiverSelected?.call(details);
    },
    fieldViewBuilder: (context, controller, focus, submit) => TextFormField(
      controller: controller,
      focusNode: focus,
      style: invoiceInput,
      validator: widget.validator,
      scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 220),
      onFieldSubmitted: (_) => submit(),
    ),
    optionsViewBuilder: (context, select, options) {
      final highlighted = AutocompleteHighlightedOption.of(context);
      return Material(
        elevation: 5,
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 210),
          child: ListView.builder(
            primary: false,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            itemCount: options.length,
            itemBuilder: (context, index) {
              final option = options.elementAt(index);
              final receiver = option.receiver;
              final description = receiver == null
                  ? ''
                  : [
                      receiver.phone,
                      receiver.address,
                      receiver.gst,
                      receiver.state,
                      receiver.code,
                    ].where((text) => text.isNotEmpty).join(' · ');
              return InkWell(
                onTap: () => select(option),
                child: Ink(
                  color: highlighted == index ? const Color(0xFFFFF3EB) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 13,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(option.value, style: invoiceInput),
                        if (description.isNotEmpty)
                          Text(
                            description,
                            style: const TextStyle(
                              color: invoiceMuted,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
  );

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }
}
