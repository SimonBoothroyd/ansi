/// "Households": the section of `/account` that lists every household the
/// person is in and holds the doors between them (0062). Move this phone to
/// another one, invite someone, join with a code, start your own, leave one.
///
/// Every door is a server call, so the section is online-only. It lists
/// nothing offline and says why. Moving the phone is
/// `SessionController.switchHousehold`: it waits for this phone's writes to
/// upload, lets the server choose, and re-syncs. The `/connecting` screen
/// covers the re-sync.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/money.dart';
import '../../../core/sync/session.dart';
import '../../../core/sync/sync_health.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_toast.dart';
import '../../../shared/write.dart';
import '../data/household_providers.dart';
import '../domain/households_repository.dart';

class HouseholdsSection extends ConsumerWidget {
  const HouseholdsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listing = ref.watch(myHouseholdsProvider);
    final reachable = ref.watch(serverReachableProvider).value ?? true;
    final households = listing.asData?.value;

    if (households == null) {
      return FItemGroup(
        children: [
          FItem(
            prefix: const Icon(FLucideIcons.house),
            title: Text(
              listing.isLoading && reachable
                  ? 'Finding your households…'
                  : 'Your households need a connection',
            ),
            subtitle: listing.hasError || !reachable
                ? const Text('Switching, inviting and joining happen online')
                : null,
            onPress: listing.hasError
                ? () => ref.invalidate(myHouseholdsProvider)
                : null,
          ),
        ],
      );
    }

    // The server marks the household this phone's token acts in, which is
    // the one it syncs.
    final current = households.where((h) => h.current).firstOrNull;
    final here = current?.id;
    final ownsOne = households.any((h) => h.owns);

    return FItemGroup(
      children: [
        for (final h in households)
          FItem(
            prefix: Icon(
              h.id == here ? FLucideIcons.house : FLucideIcons.doorOpen,
            ),
            title: Text(h.name),
            subtitle: Text(householdLine(h)),
            suffix: Text(
              h.id == here ? 'this phone' : 'Move here',
              style: ansiMono(
                size: 11,
                color: h.id == here ? AnsiColors.muted : AnsiColors.herbDeep,
              ),
            ),
            onPress: h.id == here
                ? null
                : () =>
                      unawaited(_other(context, h, currentName: current?.name)),
          ),
        if (current != null && current.hasRoom)
          FItem(
            prefix: const Icon(FLucideIcons.userPlus),
            title: const Text('Invite someone'),
            subtitle: Text('A code to join ${current.name}'),
            onPress: () => unawaited(_invite(context)),
          ),
        FItem(
          prefix: const Icon(FLucideIcons.keyRound),
          title: const Text('Join with a code'),
          onPress: () => unawaited(_join(context)),
        ),
        if (!ownsOne)
          FItem(
            prefix: const Icon(FLucideIcons.housePlus),
            title: const Text('Start your own household'),
            subtitle: current == null
                ? null
                : Text('With ${current.name}’s recipes, or fresh'),
            onPress: () => unawaited(_create(context, from: current)),
          ),
      ],
    );
  }
}

/// `Simon · Wren · yours · €`: who lives there, whether it is the person's
/// own, and its currency when that is not dollars.
String householdLine(HouseholdChoice h) => [
  if (h.memberNames.isNotEmpty) h.memberNames.join(' · '),
  if (h.owns) 'yours',
  if (h.currency != Currency.usd.code) Currency.of(h.currency).symbol,
].join(' · ');

/// Runs one household change through the session: the server call, then the
/// phone's move. Returns null when it landed, else the sentence to show.
Future<String?> runHouseholdChange(
  ProviderContainer container,
  Future<String> Function(HouseholdsRepository repo) call,
) async {
  final repo = container.read(householdsRepositoryProvider);
  try {
    await container
        .read(sessionControllerProvider.notifier)
        .switchHousehold(() => call(repo));
    return null;
  } on HouseholdRefused catch (e) {
    return e.message;
  } on PendingUploadsException {
    return PendingUploadsException.message;
  } on SessionBusyException {
    return SessionBusyException.message;
  } on Exception {
    return 'Couldn’t reach the server. Try again when you’re online.';
  }
}

/// A household that is not this phone's: move here, or leave it.
Future<void> _other(
  BuildContext context,
  HouseholdChoice h, {
  required String? currentName,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final choice = await showAnsiDialog<String>(
    context: context,
    builder: (context, style, animation) => FDialog(
      animation: animation,
      title: Text(h.name, style: ansiSerif(size: AnsiType.heading)),
      body: Text(
        currentName == null
            ? 'This phone loads its recipes, weeks and shopping.'
            : 'This phone loads its recipes, weeks and shopping. '
                  '$currentName stays as it is.',
        style: ansiSans(size: 14, color: AnsiColors.muted),
      ),
      actions: [
        FButton(
          onPress: () => Navigator.of(context).pop('move'),
          child: const Text('Move this phone here'),
        ),
        FButton(
          variant: FButtonVariant.outline,
          onPress: () => Navigator.of(context).pop('leave'),
          child: Text('Leave ${h.name}'),
        ),
        FButton(
          variant: FButtonVariant.ghost,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
  if (!context.mounted || choice == null) return;
  final host = hostContextOf(context);
  if (choice == 'move') {
    final problem = await runHouseholdChange(
      container,
      (repo) => repo.chooseHousehold(h.id),
    );
    if (problem != null && host.context.mounted) {
      await refuseAnsi(host.context, title: 'Couldn’t move', body: problem);
    }
    return;
  }

  final others = h.memberNames.length - 1;
  final yes = await askAnsi(
    context,
    title: 'Leave ${h.name}?',
    body: h.owns && others == 0
        ? 'You’re its only member, so ${h.name} and everything in it goes.'
        : 'It stays for everyone else. A new code brings you back.',
    confirm: 'Leave',
    destructive: true,
  );
  if (!yes) return;
  String? problem;
  try {
    await container.read(householdsRepositoryProvider).leaveHousehold(h.id);
  } on HouseholdRefused catch (e) {
    problem = e.message;
  } on Exception {
    problem = 'Couldn’t reach the server. Try again when you’re online.';
  }
  container.invalidate(myHouseholdsProvider);
  if (problem != null && host.context.mounted) {
    await refuseAnsi(host.context, title: 'Couldn’t leave', body: problem);
  }
}

/// Makes a code for this phone's household and shows it.
Future<void> _invite(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final host = hostContextOf(context);
  HouseholdInvite invite;
  try {
    invite = await container.read(householdsRepositoryProvider).makeInvite();
  } on HouseholdRefused catch (e) {
    if (host.context.mounted) {
      await refuseAnsi(host.context, title: 'No code made', body: e.message);
    }
    return;
  } on Exception {
    if (host.context.mounted) {
      await refuseAnsi(
        host.context,
        title: 'No code made',
        body: 'Couldn’t reach the server. Try again when you’re online.',
      );
    }
    return;
  }
  if (!host.context.mounted) return;
  await showAnsiDialog<void>(
    context: host.context,
    builder: (context, style, animation) => FDialog(
      animation: animation,
      title: Text('Invite code', style: ansiSerif(size: AnsiType.heading)),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Text(
            invite.display,
            key: const ValueKey('invite-code'),
            textAlign: TextAlign.center,
            style: ansiMono(size: 28, weight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Text(
            'Works once, for two days. On their phone: '
            'Account, then Join with a code.',
            textAlign: TextAlign.center,
            style: ansiSans(size: 13, color: AnsiColors.muted),
          ),
        ],
      ),
      actions: [
        FButton(
          onPress: () {
            unawaited(Clipboard.setData(ClipboardData(text: invite.display)));
            showAnsiCopiedToast(context, what: 'Code');
          },
          child: const Text('Copy code'),
        ),
        FButton(
          variant: FButtonVariant.outline,
          onPress: () => popIfCurrent<void>(context),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

Future<void> _join(BuildContext context) => showAnsiSheet<void>(
  context: context,
  builder: (context) => const _JoinSheet(),
);

class _JoinSheet extends ConsumerStatefulWidget {
  const _JoinSheet();

  @override
  ConsumerState<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends ConsumerState<_JoinSheet> {
  final _field = TextEditingController();
  String get _code => _field.text;

  @override
  void initState() {
    super.initState();
    // The button reads the field, so it redraws as it is typed in.
    _field.addListener(_redraw);
  }

  void _redraw() => setState(() {});

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  String? _problem;
  bool _busy = false;

  Future<void> _submit() async {
    if (_busy || _code.trim().isEmpty) return;
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _busy = true;
      _problem = null;
    });
    final problem = await runHouseholdChange(
      container,
      (repo) => repo.joinWithCode(_code),
    );
    // On success the phone has moved, and this sheet usually went with the
    // page.
    if (!mounted) return;
    if (problem == null) {
      popIfCurrent<void>(context);
      return;
    }
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnsiSheetShell(
      title: 'Join a household',
      centerTitle: false,
      dismiss: _busy ? AnsiSheetDismiss.none : AnsiSheetDismiss.x,
      children: [
        const SizedBox(height: 8),
        FTextField(
          key: const ValueKey('join-code'),
          autofocus: true,
          hint: 'ABCD-EFGH',
          textCapitalization: TextCapitalization.characters,
          control: FTextFieldControl.managed(controller: _field),
          onSubmit: (_) => unawaited(_submit()),
        ),
        const SizedBox(height: 8),
        Text(
          _problem ?? 'Your own household stays. You can move back any time.',
          style: ansiSans(
            size: 13,
            color: _problem == null ? AnsiColors.muted : AnsiColors.aging,
          ),
        ),
        const SizedBox(height: 16),
        FButton(
          onPress: _busy || _code.trim().isEmpty
              ? null
              : () => unawaited(_submit()),
          child: Text(_busy ? 'Joining…' : 'Join'),
        ),
      ],
    );
  }
}

Future<void> _create(BuildContext context, {required HouseholdChoice? from}) =>
    showAnsiSheet<void>(
      context: context,
      builder: (context) => _CreateSheet(from: from),
    );

class _CreateSheet extends ConsumerStatefulWidget {
  const _CreateSheet({required this.from});

  /// The phone's household, offered as the one to copy.
  final HouseholdChoice? from;

  @override
  ConsumerState<_CreateSheet> createState() => _CreateSheetState();
}

class _CreateSheetState extends ConsumerState<_CreateSheet> {
  final _field = TextEditingController();
  String get _name => _field.text;

  @override
  void initState() {
    super.initState();
    // The button reads the field, so it redraws as it is typed in.
    _field.addListener(_redraw);
  }

  void _redraw() => setState(() {});

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  late Currency _currency = widget.from == null
      ? Currency.usd
      : Currency.of(widget.from!.currency);
  late bool _copy = widget.from != null;
  String? _problem;
  bool _busy = false;

  Future<void> _submit() async {
    final name = _name.trim();
    if (_busy || name.isEmpty) return;
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _busy = true;
      _problem = null;
    });
    final from = _copy ? widget.from?.id : null;
    final currency = _currency.code;
    final problem = await runHouseholdChange(
      container,
      (repo) =>
          repo.createHousehold(name: name, currency: currency, forkFrom: from),
    );
    if (!mounted) return;
    if (problem == null) {
      popIfCurrent<void>(context);
      return;
    }
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final from = widget.from;
    final dropsPrices =
        _copy && from != null && Currency.of(from.currency) != _currency;
    return AnsiSheetShell(
      title: 'Your own household',
      centerTitle: false,
      dismiss: _busy ? AnsiSheetDismiss.none : AnsiSheetDismiss.x,
      scrollable: true,
      children: [
        const SizedBox(height: 8),
        FTextField(
          key: const ValueKey('household-name'),
          autofocus: true,
          hint: 'Name it',
          textCapitalization: TextCapitalization.words,
          control: FTextFieldControl.managed(controller: _field),
        ),
        const SizedBox(height: 14),
        Text('MONEY IN', style: ansiLabel(color: AnsiColors.herb)),
        const SizedBox(height: 6),
        CurrencyChips(
          value: _currency,
          onChanged: (c) => setState(() => _currency = c),
        ),
        if (from != null) ...[
          const SizedBox(height: 14),
          FSwitch(
            key: const ValueKey('household-copy'),
            label: Text(
              'Bring ${from.name}’s recipes and ingredients',
              style: ansiSans(size: 14),
            ),
            value: _copy,
            onChange: (on) => setState(() => _copy = on),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          _problem ??
              [
                'Weeks, shopping and receipts start empty.',
                if (dropsPrices) 'Saved prices stay behind.',
                'This phone moves there.',
              ].join(' '),
          style: ansiSans(
            size: 13,
            color: _problem == null ? AnsiColors.muted : AnsiColors.aging,
          ),
        ),
        const SizedBox(height: 16),
        FButton(
          onPress: _busy || _name.trim().isEmpty
              ? null
              : () => unawaited(_submit()),
          child: Text(_busy ? 'Making it…' : 'Start it'),
        ),
      ],
    );
  }
}

/// One chip per offered currency, by its sign. Wraps on a phone.
class CurrencyChips extends StatelessWidget {
  const CurrencyChips({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final Currency value;
  final ValueChanged<Currency> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final c in Currency.offered)
        AnsiChip(
          key: ValueKey('currency-${c.code}'),
          mono: true,
          label: c.symbol == c.code ? c.code : '${c.symbol} ${c.code}',
          selected: c == value,
          onTap: () => onChanged(c),
        ),
    ],
  );
}
