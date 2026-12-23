import 'dart:async';
import 'dart:convert';
import 'dart:io' show PathNotFoundException;

import 'package:code_forge/code_forge.dart'
    show
        CodeForgeController,
        CodeForgeControllerEditing,
        CodeForgeDocument,
        UndoRedoController;
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/editor/editor.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'editor_view.dart';

export 'package:code_forge/code_forge.dart' show CodeForgeDocument;
export 'package:fl_clash/features/editor/editor.dart'
    show EditorSchema, readRelaxed;
export 'editor_view.dart' show EditorView, EditorViewState, editorNativeReady;

/// Opens [path] off the UI isolate, or [ifMissing] when nothing is there.
Future<CodeForgeDocument> openEditorFile(
  String path, {
  String ifMissing = '',
}) async {
  try {
    return await CodeForgeDocument.openFile(path);
  } on PathNotFoundException {
    return CodeForgeDocument.fromText(ifMissing);
  }
}

/// The edited text, read off the UI isolate when it is long.
abstract interface class EditorContent {
  @visibleForTesting
  const factory EditorContent.text(String text) = _TextContent;

  Future<String> readText();

  Future<Uint8List> readBytes();
}

class _EditedContent implements EditorContent {
  const _EditedContent(this._controller);

  final CodeForgeController _controller;

  @override
  Future<String> readText() => _controller.readText();

  @override
  Future<Uint8List> readBytes() => _controller.readBytes();
}

class _TextContent implements EditorContent {
  const _TextContent(this._text);

  final String _text;

  @override
  Future<String> readText() async => _text;

  @override
  Future<Uint8List> readBytes() async => utf8.encode(_text);
}

/// [load] runs as the page mounts; open files in it with [openEditorFile].
class EditorPage extends ConsumerStatefulWidget {
  final String title;
  final String? content;
  final Future<CodeForgeDocument> Function()? load;
  final Language language;
  final bool titleEditable;

  /// Applied to what opens as one edit, which leaves it to save and undo.
  final String Function(String text)? edit;

  /// A returned future is the save still running: until it completes the
  /// page takes no second save and no pointer.
  final FutureOr<void> Function(
    BuildContext context,
    String title,
    EditorContent content,
  )?
  onSave;

  /// Asked only when the text or the title has changed.
  final Future<bool> Function(
    BuildContext context,
    String title,
    EditorContent content,
  )?
  onPop;
  final bool? readOnly;
  final EditorSchema schema;

  const EditorPage({
    super.key,
    required this.title,
    this.content,
    this.load,
    this.titleEditable = false,
    this.edit,
    this.onSave,
    this.onPop,
    this.readOnly,
    this.language = Language.yaml,
    this.schema = EditorSchema.config,
  }) : assert(content == null || load == null);

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage>
    with RouteSettledMixin<EditorPage> {
  final _editorKey = GlobalKey<EditorViewState>();
  late UndoRedoController _undoController;
  late TextEditingController _titleController;
  late bool readOnly = false;
  CodeForgeDocument? _document;
  CodeForgeDocument? _heldDocument;
  var _openGeneration = 0;
  bool _saving = false;
  ({bool isDirty, bool canUndo, bool canRedo}) _barState = (
    isDirty: false,
    canUndo: false,
    canRedo: false,
  );

  EditorViewState? get _editor => _editorKey.currentState;

  Map<ShortcutActivator, VoidCallback> get _shortcuts {
    final apple = switch (defaultTargetPlatform) {
      TargetPlatform.macOS || TargetPlatform.iOS => true,
      _ => false,
    };
    SingleActivator primary(LogicalKeyboardKey key, {bool alt = false}) =>
        SingleActivator(
          key,
          control: !apple,
          meta: apple,
          alt: alt,
          includeRepeats: false,
        );
    return {
      primary(LogicalKeyboardKey.keyS): _handleSave,
      primary(LogicalKeyboardKey.keyF): _searchFromKeys,
      // `Cmd + H` hides the application on macOS before the page sees it.
      apple
          ? primary(LogicalKeyboardKey.keyF, alt: true)
          : primary(LogicalKeyboardKey.keyH): () =>
          _searchFromKeys(replace: true),
    };
  }

  bool get _isDirty {
    final controller = _editor?.controller;
    return controller != null &&
        (controller.isModified || _titleController.text != widget.title);
  }

  @override
  void initState() {
    super.initState();
    readOnly = widget.readOnly ?? widget.onSave == null;
    _undoController = UndoRedoController()..addListener(_syncBarState);
    _titleController = TextEditingController(text: widget.title)
      ..addListener(_syncBarState);
    final load = widget.load;
    final content = widget.content;
    if (!isEditorNativeReady) {
      return;
    }
    if (load != null) {
      unawaited(_open(load));
    } else if (content != null) {
      unawaited(_open(() => CodeForgeDocument.fromText(content)));
    }
  }

  @override
  void didUpdateWidget(covariant EditorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final content = widget.content;
    if (widget.load == null &&
        content != null &&
        content != oldWidget.content &&
        isEditorNativeReady) {
      unawaited(_open(() => CodeForgeDocument.fromText(content)));
    }
  }

  ({bool isDirty, bool canUndo, bool canRedo}) get _currentBarState => (
    isDirty: _isDirty,
    canUndo:
        _undoController.canUndo ||
        (_editor?.controller?.isComposingActive ?? false),
    canRedo: _undoController.canRedo,
  );

  void _syncBarState() {
    final next = _currentBarState;
    if (next != _barState) {
      setState(() => _barState = next);
    }
  }

  void _handleReady() {
    final controller = _editor?.controller;
    controller?.addListener(_syncBarState);
    _syncBarState();
    final edit = widget.edit;
    if (controller != null && edit != null) {
      unawaited(_applyEdit(controller, edit));
    }
  }

  Future<void> _applyEdit(
    CodeForgeController controller,
    String Function(String text) edit,
  ) async {
    final document = await CodeForgeDocument.fromText(edit(controller.text));
    if (mounted && _editor?.controller == controller) {
      controller.replaceDocument(document);
    }
    document.dispose();
  }

  @override
  void didSettleRoute() {
    final held = _heldDocument;
    _heldDocument = null;
    if (held != null) {
      _show(held);
    }
  }

  Future<void> _open(Future<CodeForgeDocument> Function() open) async {
    final generation = ++_openGeneration;
    final document = await globalState.safeRun(() async {
      try {
        return await open();
      } catch (_) {
        if (!mounted) return null;
        rethrow;
      }
    }, silence: false);
    if (!mounted || generation != _openGeneration) {
      document?.dispose();
      return;
    }
    if (document == null) {
      // The error dialog is on top, so pop() would close it instead.
      final route = ModalRoute.of(context);
      if (route != null) {
        Navigator.of(context).removeRoute(route);
      }
      return;
    }
    if (!routeSettled) {
      _heldDocument?.dispose();
      _heldDocument = document;
      return;
    }
    _show(document);
  }

  void _show(CodeForgeDocument document) {
    final previous = _document;
    setState(() {
      _document = document;
      _barState = _currentBarState;
    });
    previous?.dispose();
  }

  @override
  void dispose() {
    _undoController.dispose();
    _titleController.dispose();
    _document?.dispose();
    _heldDocument?.dispose();
    super.dispose();
  }

  late final _dismiss = _DismissAction(this);

  // A word composing in any field of the page keeps Escape for its input
  // method.
  bool get _isComposing {
    final focus = FocusManager.instance.primaryFocus;
    final text = _editor?.controller;
    if (text != null && focus == text.focusNode) return text.isComposingActive;
    final field = focus?.context?.findAncestorStateOfType<EditableTextState>();
    return field?.textEditingValue.composing.isValid ?? false;
  }

  bool get _isOnTop =>
      routesCarrying(context).every((route) => route.isCurrent);

  void _popAbove() {
    final below = routesCarrying(
      context,
    ).lastWhere((route) => !route.isCurrent);
    unawaited(below.navigator?.maybePop());
  }

  void _handleSearch() {
    _editor?.search();
  }

  // Only the keys search for what is selected in the text they are typed in.
  void _searchFromKeys({bool replace = false}) {
    final text = _editor?.controller;
    final typedInText = text?.focusNode?.hasFocus ?? false;
    _editor?.search(
      replace: replace,
      query: typedInText ? text!.selectedLineText : null,
    );
  }

  void _commitComposing() {
    _editor?.controller?.commitComposition();
  }

  void _handleSave() {
    final onSave = widget.onSave;
    if (onSave == null || readOnly || _saving) {
      return;
    }
    _commitComposing();
    if (!_isDirty) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      Navigator.of(context).popUntil((above) => above == route);
    }
    final saved = onSave(
      context,
      _titleController.text,
      _EditedContent(_editor!.controller!),
    );
    if (saved is! Future<void>) {
      return;
    }
    setState(() => _saving = true);
    unawaited(
      saved.whenComplete(() {
        if (mounted) setState(() => _saving = false);
      }),
    );
  }

  Future<bool> _handlePop(BuildContext context) async {
    final onPop = widget.onPop;
    _commitComposing();
    if (onPop == null || !_isDirty) {
      return true;
    }
    final res = await onPop(
      context,
      _titleController.text,
      _EditedContent(_editor!.controller!),
    );
    return res && context.mounted;
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final isReady = _document != null;
    final lineWrap = ref.watch(
      appSettingProvider.select((state) => state.editorLineWrap),
    );
    final fontSize = ref.watch(
      appSettingProvider.select((state) => state.editorFontSize),
    );
    return PopGuard(
      onPop: _handlePop,
      child: CallbackShortcuts(
        bindings: _shortcuts,
        child: Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.escape): _CloseFindIntent(),
          },
          child: Actions(
            actions: {_CloseFindIntent: _dismiss, DismissIntent: _dismiss},
            child: FocusScope(
              autofocus: true,
              child: Scaffold(
                titleWidget: _EditorTitleField(
                  controller: _titleController,
                  enabled: widget.titleEditable,
                ),
                iconActions: [
                  IconButtonData(
                    glyph: AppGlyphs.search,
                    tooltip: appLocalizations.search,
                    onPressed: isReady ? _handleSearch : null,
                  ),
                ],
                confirmationAction: widget.onSave == null
                    ? null
                    : IconButtonData(
                        glyph: AppGlyphs.check,
                        tooltip: appLocalizations.save,
                        onPressed: _barState.isDirty && !_saving
                            ? _handleSave
                            : null,
                      ),
                menuItems: [
                  PopupMenuItem(
                    glyph: AppGlyphs.undo,
                    label: appLocalizations.undo,
                    onPressed: _barState.canUndo ? _undoController.undo : null,
                  ),
                  PopupMenuItem(
                    glyph: AppGlyphs.redo,
                    label: appLocalizations.redo,
                    onPressed: _barState.canRedo ? _undoController.redo : null,
                  ),
                  PopupMenuItem(
                    glyph: AppGlyphs.textSize,
                    label: appLocalizations.fontSize,
                    subItems: [
                      for (final size in EditorFontSize.values)
                        PopupMenuItem(
                          label: switch (size) {
                            EditorFontSize.standard =>
                              appLocalizations.standard,
                            EditorFontSize.large => appLocalizations.large,
                            EditorFontSize.extraLarge =>
                              appLocalizations.extraLarge,
                          },
                          checked: size == fontSize,
                          onPressed: () => ref
                              .read(appSettingProvider.notifier)
                              .update(
                                (state) => state.copyWith(editorFontSize: size),
                              ),
                        ),
                    ],
                  ),
                  PopupMenuItem(
                    glyph: AppGlyphs.wrap,
                    label: appLocalizations.lineWrap,
                    checked: lineWrap,
                    onPressed: () => ref
                        .read(appSettingProvider.notifier)
                        .update(
                          (state) => state.copyWith(editorLineWrap: !lineWrap),
                        ),
                  ),
                ],
                body: AbsorbPointer(
                  absorbing: _saving,
                  child: EditorView(
                    key: _editorKey,
                    document: _document,
                    language: widget.language,
                    schema: widget.schema,
                    readOnly: readOnly,
                    undoController: _undoController,
                    onReady: _handleReady,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditorTitleField extends StatelessWidget {
  const _EditorTitleField({required this.controller, required this.enabled});

  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final isMobileView = ViewScope.isMobileOf(context);
    final pushed = isMobileView &&
        ModalRoute.of(context)?.impliesAppBarDismissal == true;
    final style = pushed
        ? AppTextStyle.headline.of(context)
        : AppTextStyle.pageTitle.of(context);
    return TextField(
      maxLength: TextInputLimits.name,
      enabled: enabled,
      controller: controller,
      decoration: InputDecoration(
        border: const NoInputBorder(),
        counter: const SizedBox(),
        hintText: context.appLocalizations.unnamed,
      ),
      style: style,
      autofocus: false,
    );
  }
}

// Not a DismissIntent, which a focused text field takes for itself.
class _CloseFindIntent extends Intent {
  const _CloseFindIntent();
}

/// Escape, or the platform's dismiss, closes whatever route is above the page,
/// such as a menu, and otherwise find for the whole page; the page itself is
/// left to the app.
class _DismissAction extends Action<Intent> {
  _DismissAction(this._page);

  final _EditorPageState _page;

  @override
  bool isEnabled(Intent intent) =>
      !_page._isOnTop ||
      _page._isComposing ||
      (_page._editor?.isSearching ?? false);

  @override
  bool consumesKey(Intent intent) => !_page._isOnTop || !_page._isComposing;

  @override
  void invoke(Intent intent) {
    if (!_page._isOnTop) {
      _page._popAbove();
    } else if (!_page._isComposing) {
      _page._editor?.closeSearch();
    }
  }
}
