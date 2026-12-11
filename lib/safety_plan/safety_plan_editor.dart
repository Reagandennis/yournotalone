import 'package:flutter/material.dart';

import '../auth/auth_ui.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../l10n/l10n.dart';
import '../unsaved_work.dart';
import 'safety_plan.dart';
import 'safety_plan_screen.dart';

/// Making or changing the plan: every step on one page, in order, each
/// with a few ideas to tap in and room for the person's own words.
class SafetyPlanEditor extends StatefulWidget {
  const SafetyPlanEditor({super.key, required this.initial, this.store});

  final SafetyPlan initial;

  /// For tests; the app's own otherwise.
  final SafetyPlanStore? store;

  /// Pops with the plan as saved, or null if nothing was saved.
  static Route<SafetyPlan> route(SafetyPlan initial, {SafetyPlanStore? store}) =>
      MaterialPageRoute(
        builder: (_) => SafetyPlanEditor(initial: initial, store: store),
      );

  @override
  State<SafetyPlanEditor> createState() => _SafetyPlanEditorState();
}

typedef _ContactFields = ({
  TextEditingController name,
  TextEditingController phone,
});

class _SafetyPlanEditorState extends State<SafetyPlanEditor> {
  SafetyPlanStore get _store => widget.store ?? SafetyPlanStore.instance;

  late final Map<PlanStep, List<TextEditingController>> _texts = {
    PlanStep.warningSigns: _controllers(widget.initial.warningSigns),
    PlanStep.coping: _controllers(widget.initial.coping),
    PlanStep.distractions: _controllers(widget.initial.distractions),
    PlanStep.safeSpace: _controllers(widget.initial.safeSpace),
    PlanStep.reasons: _controllers(widget.initial.reasons),
  };
  late final List<_ContactFields> _people = _contacts(widget.initial.people);
  late final List<_ContactFields> _pros = _contacts(
    widget.initial.professionals,
  );
  late final TextEditingController _message = _listen(
    TextEditingController(text: widget.initial.message),
  );

  bool _dirty = false;
  bool _saving = false;

  TextEditingController _listen(TextEditingController controller) {
    controller.addListener(_changed);
    return controller;
  }

  void _changed() {
    if (!_dirty && mounted) setState(() => _dirty = true);
  }

  List<TextEditingController> _controllers(List<String> texts) => [
    for (final text in texts) _listen(TextEditingController(text: text)),
  ];

  _ContactFields _contactFields([PlanContact? contact]) => (
    name: _listen(TextEditingController(text: contact?.name ?? '')),
    phone: _listen(TextEditingController(text: contact?.phone ?? '')),
  );

  List<_ContactFields> _contacts(List<PlanContact> contacts) => [
    for (final contact in contacts) _contactFields(contact),
  ];

  @override
  void dispose() {
    for (final list in _texts.values) {
      for (final controller in list) {
        controller.dispose();
      }
    }
    for (final fields in [..._people, ..._pros]) {
      fields.name.dispose();
      fields.phone.dispose();
    }
    _message.dispose();
    super.dispose();
  }

  SafetyPlan _plan() {
    List<String> texts(PlanStep step) => [
      for (final c in _texts[step]!)
        if (c.text.trim().isNotEmpty) c.text.trim(),
    ];
    List<PlanContact> contacts(List<_ContactFields> fields) => [
      for (final f in fields)
        PlanContact(name: f.name.text.trim(), phone: f.phone.text.trim()),
    ].where((c) => !c.isEmpty).toList();
    final l10n = context.l10n;
    final message = _message.text.trim();
    return SafetyPlan(
      warningSigns: texts(PlanStep.warningSigns),
      coping: texts(PlanStep.coping),
      distractions: texts(PlanStep.distractions),
      people: contacts(_people),
      professionals: contacts(_pros),
      safeSpace: texts(PlanStep.safeSpace),
      reasons: texts(PlanStep.reasons),
      // The app's own words aren't stored, so a change of language
      // changes them too.
      message: message == l10n.safetyPlanDefaultMessage ? '' : message,
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await _store.save(_plan());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.safetyPlanSaved)),
      );
      Navigator.of(context).pop(saved);
    } catch (e) {
      debugPrint('Safety plan not saved: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.safetyPlanSaveFailed)),
      );
    }
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.safetyPlanDeleteTitle),
        content: Text(l10n.safetyPlanDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: context.brand.red),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _store.clear();
    if (mounted) Navigator.of(context).pop(const SafetyPlan());
  }

  void _add(PlanStep step, [String text = '']) {
    setState(() {
      _texts[step]!.add(_listen(TextEditingController(text: text)));
      _dirty = true;
    });
  }

  void _remove(List<Object> list, Object item) {
    setState(() {
      list.remove(item);
      _dirty = true;
    });
    // Once the field it belonged to has gone from the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      switch (item) {
        case TextEditingController controller:
          controller.dispose();
        case (
          name: TextEditingController name,
          phone: TextEditingController phone,
        ):
          name.dispose();
          phone.dispose();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    return UnsavedWorkGuard(
      hasUnsavedWork: _dirty && !_saving,
      child: Scaffold(
        body: SafeArea(
          child: ReadableWidth(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 40),
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: BackChip(),
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.safetyPlanTitle,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                const PillarStripe(),
                const SizedBox(height: 12),
                Text(
                  l10n.safetyPlanEditorIntro,
                  style: TextStyle(fontSize: 14, color: c.textMuted, height: 1.5),
                ),
                const SizedBox(height: 8),
                for (final (i, step) in PlanStep.values.indexed)
                  _section(context, i + 1, step),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: AuthSubmitButton(
                    label: l10n.commonSave,
                    loading: _saving,
                    onPressed: _save,
                  ),
                ),
                if (!widget.initial.isEmpty) ...[
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: _delete,
                      style: TextButton.styleFrom(foregroundColor: c.red),
                      child: Text(l10n.safetyPlanDelete),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(BuildContext context, int number, PlanStep step) {
    final c = context.brand;
    final l10n = context.l10n;
    final children = <Widget>[];
    switch (step) {
      case PlanStep.people:
        children
          ..addAll([for (final f in _people) _contactRow(context, _people, f)])
          ..add(
            _addButton(
              l10n.safetyPlanAddPerson,
              () => setState(() {
                _people.add(_contactFields());
                _dirty = true;
              }),
            ),
          )
          ..add(_note(context, l10n.safetyPlanPhoneHint))
          ..add(const SizedBox(height: 12))
          ..add(
            TextField(
              controller: _message,
              minLines: 2,
              maxLines: 4,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l10n.safetyPlanMessageLabel,
                hintText: l10n.safetyPlanDefaultMessage,
                helperText: l10n.safetyPlanMessageHelp,
                helperMaxLines: 3,
              ),
            ),
          );
      case PlanStep.professionals:
        children
          ..addAll([for (final f in _pros) _contactRow(context, _pros, f)])
          ..add(
            _addButton(
              l10n.safetyPlanAddContact,
              () => setState(() {
                _pros.add(_contactFields());
                _dirty = true;
              }),
            ),
          );
      default:
        final list = _texts[step]!;
        final taken = {for (final ctl in list) ctl.text.trim().toLowerCase()};
        final ideas = [
          for (final idea in step.ideas(l10n))
            if (!taken.contains(idea.toLowerCase())) idea,
        ];
        children
          ..addAll([
            for (final controller in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: controller,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: l10n.safetyPlanItemHint,
                    counterText: '',
                    suffixIcon: IconButton(
                      tooltip: l10n.commonRemove,
                      icon: const Icon(Icons.close_rounded, size: 19),
                      onPressed: () => _remove(list, controller),
                    ),
                  ),
                ),
              ),
          ])
          ..add(_addButton(l10n.safetyPlanAddItem, () => _add(step)));
        if (ideas.isNotEmpty) {
          children.addAll([
            const SizedBox(height: 4),
            Text(
              l10n.safetyPlanIdeas,
              style: TextStyle(fontSize: 12.5, color: c.textMuted),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final idea in ideas)
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    label: Text(idea),
                    onPressed: () => _add(step, idea),
                  ),
              ],
            ),
          ]);
        }
    }

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.tint(step.color, 0.16),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: c.accent(step.color),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  step.title(l10n),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            step.hint(l10n),
            style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.45),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _contactRow(
    BuildContext context,
    List<_ContactFields> list,
    _ContactFields fields,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: fields.name,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: l10n.safetyPlanName,
                counterText: '',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: fields.phone,
              maxLength: 25,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: l10n.safetyPlanPhone,
                counterText: '',
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.commonRemove,
            icon: const Icon(Icons.close_rounded, size: 19),
            onPressed: () => _remove(list, fields),
          ),
        ],
      ),
    );
  }

  Widget _addButton(String label, VoidCallback onPressed) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.add_rounded, size: 19),
      label: Text(label),
    ),
  );

  Widget _note(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        color: context.brand.textMuted,
        height: 1.4,
      ),
    ),
  );
}
