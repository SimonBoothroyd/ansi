/// "Your homes": the section of `/account` that shows the one household the
/// person is in, a card per home. The home they live in is open and holds its
/// own settings (the week, the money, the kitchen); a tap on another home's
/// card moves them there. *Add a home* and *Invite someone* are the two chips
/// under the cards; the `⋯` on the header holds the two acts that take them
/// out of this household: start a new one, join another.
///
/// Every door is a server call, so the doors are online-only; offline the open
/// card still shows from this phone's own copy, and one line says the rest
/// need a connection. Moving is `SessionController.switchHousehold`: it waits
/// for this phone's writes to upload, lets the server choose, and re-syncs.
/// The `/connecting` screen covers the re-sync.
///
/// Starting or joining another household takes the person out of this one.
/// The confirm is ordinary, never red: what goes, and what stays with whom,
/// or, for the last one out, that the household is deleted. Everything is
/// soft-deleted on the server.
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
import '../../../shared/ansi_more_trigger.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_toast.dart';
import '../../../shared/tour_anchor.dart';
import '../../../shared/write.dart';
import '../../feast/presentation/feast_view_models.dart';
import '../data/household_providers.dart';
import '../domain/households_repository.dart';

class HouseholdHomesSection extends ConsumerWidget {
  const HouseholdHomesSection({
    this.here = const SizedBox.shrink(),
    this.wide = false,
    super.key,
  });

  /// The open card's body: the settings of the home the person lives in.
  final Widget here;

  /// Lays the cards side by side: the open one, then a column of the rest.
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listing = ref.watch(myHouseholdProvider);
    final reachable = ref.watch(serverReachableProvider).value ?? true;
    final household = listing.asData?.value;
    final session = ref.watch(sessionControllerProvider);
    // The home this phone shows is the one the person lives in.
    final here = session is SessionReady ? session.session.householdId : null;

    if (household == null || household.homes.isEmpty) {
      // The server's list is out of reach, but the home this phone shows is
      // on it, so its card still opens from this phone's own copy.
      final name = ref.watch(homeNameProvider).asData?.value;
      return _Section(
        header: const _Header(),
        cards: [_HomeCard.open(name: name ?? 'This home', body: this.here)],
        wide: wide,
        foot: FItemGroup(
          children: [
            FItem(
              title: Text(
                listing.isLoading && reachable
                    ? 'Finding your other homes…'
                    : 'Your other homes need a connection',
                style: ansiSans(size: 14, color: AnsiColors.muted),
              ),
              subtitle: listing.hasError || !reachable
                  ? const Text('Moving, inviting and joining happen online')
                  : null,
              onPress: listing.hasError
                  ? () => ref.invalidate(myHouseholdProvider)
                  : null,
            ),
          ],
        ),
      );
    }

    final current = household.homes.where((h) => h.id == here).firstOrNull;
    return _Section(
      header: _Header(household: household),
      wide: wide,
      cards: [
        if (current != null)
          _HomeCard.open(
            key: ValueKey('home-${current.id}'),
            name: current.name,
            line: homeLine(current),
            body: this.here,
          ),
        for (final home in household.homes)
          if (home.id != here)
            _HomeCard.closed(
              key: ValueKey('home-${home.id}'),
              name: home.name,
              line: homeLine(home),
              onMove: () => unawaited(_move(context, home)),
            ),
      ],
      foot: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (current != null)
            AnsiChip(
              key: const ValueKey('add-home'),
              label: 'Add a home',
              icon: const Icon(FLucideIcons.housePlus, size: 14),
              selected: false,
              onTap: () => unawaited(_addHome(context, from: current)),
            ),
          AnsiChip(
            key: const ValueKey('invite'),
            label: 'Invite someone',
            icon: const Icon(FLucideIcons.userPlus, size: 14),
            selected: false,
            onTap: () => unawaited(_invite(context)),
          ),
        ],
      ),
    );
  }
}

/// The header, the cards and what sits under them. The cards, whichever
/// state they are in, are the tour's `account.homes`: both homes releases
/// keep them.
class _Section extends StatelessWidget {
  const _Section({
    required this.header,
    required this.cards,
    required this.foot,
    required this.wide,
  });

  final Widget header;
  final List<Widget> cards;
  final Widget foot;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 10);
    final Widget laid;
    if (wide && cards.length > 1) {
      laid = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: cards.first),
          const SizedBox(width: 14),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, card) in cards.skip(1).indexed) ...[
                  if (i > 0) gap,
                  card,
                ],
              ],
            ),
          ),
        ],
      );
    } else {
      laid = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, card) in cards.indexed) ...[if (i > 0) gap, card],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        TourAnchor(id: 'account.homes', child: laid),
        const SizedBox(height: 10),
        foot,
      ],
    );
  }
}

/// A home: its name and who lives there over a herb wash when it is the one
/// lived in, holding [body]; otherwise one line ending in *Move here*, and a
/// tap anywhere on it moves you there.
class _HomeCard extends StatelessWidget {
  const _HomeCard.open({
    required this.name,
    required this.body,
    this.line,
    super.key,
  }) : onMove = null;

  const _HomeCard.closed({
    required this.name,
    required this.line,
    required VoidCallback this.onMove,
    super.key,
  }) : body = null;

  final String name;
  final String? line;
  final Widget? body;
  final VoidCallback? onMove;

  @override
  Widget build(BuildContext context) {
    final open = onMove == null;
    final line = this.line;
    final head = Container(
      color: open ? AnsiColors.herbSoft : AnsiColors.surface,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        children: [
          Icon(
            open ? FLucideIcons.house : FLucideIcons.doorOpen,
            size: 16,
            color: AnsiColors.herb,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: ansiSerif(size: AnsiType.row)),
                if (line != null && line.isNotEmpty)
                  Text(
                    line,
                    style: ansiMono(size: 10.5, color: AnsiColors.muted),
                  ),
              ],
            ),
          ),
          Text(
            open ? 'you live here' : 'Move here',
            style: ansiMono(
              size: 11,
              color: open ? AnsiColors.muted : AnsiColors.herbDeep,
            ),
          ),
        ],
      ),
    );
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(AnsiRadii.card),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AnsiColors.surface,
          border: Border.all(color: AnsiColors.line),
          borderRadius: BorderRadius.circular(AnsiRadii.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            head,
            if (body case final body?)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: body,
              ),
          ],
        ),
      ),
    );
    return open ? card : FTappable(onPress: onMove, child: card);
  }
}

/// The section's header: its name, and behind `⋯` the two acts that take the
/// person out of this household. Without a [household] there is nothing to
/// act on, so no `⋯`.
class _Header extends StatelessWidget {
  const _Header({this.household});

  final Household? household;

  @override
  Widget build(BuildContext context) {
    final household = this.household;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text('YOUR HOMES', style: ansiLabel(color: AnsiColors.herb)),
          ),
          if (household != null)
            FPopoverMenu(
              menuBuilder: (_, controller, _) => [
                FItemGroup(
                  children: [
                    FItem(
                      prefix: const Icon(FLucideIcons.sprout),
                      title: const Text('Start a new household'),
                      onPress: () {
                        unawaited(controller.hide());
                        unawaited(_start(context, household));
                      },
                    ),
                    FItem(
                      prefix: const Icon(FLucideIcons.keyRound),
                      title: const Text('Join another household'),
                      onPress: () {
                        unawaited(controller.hide());
                        unawaited(_join(context, household));
                      },
                    ),
                  ],
                ),
              ],
              builder: (context, controller, _) => AnsiMoreTrigger(
                key: const ValueKey('household-acts'),
                compact: true,
                onTap: controller.toggle,
              ),
            )
          else
            const SizedBox(height: 32),
        ],
      ),
    );
  }
}

/// `Simon · Wren · €`: who lives there, and its currency when that is not
/// dollars.
String homeLine(Home home) => [
  ...home.livingHere,
  if (home.currency != Currency.usd.code) Currency.of(home.currency).symbol,
].join(' · ');

/// `Sam`, `Sam and Kit`, `Sam, Kit and Jo`.
String _andList(List<String> names) => names.length <= 1
    ? names.join()
    : '${names.take(names.length - 1).join(', ')} and ${names.last}';

/// What leaving [household] costs the signed-in person, for the confirm
/// inside Start and Join.
///
/// Others remain: their name, ticks and place on meals go, and the rest stays
/// with the others, named. The last one out: the household is deleted. An
/// ordinary confirm either way, because the server soft-deletes it.
({String title, String body}) leavingWords(Household household) {
  final others = household.others;
  final name = household.name;
  return (
    title: 'Leave $name?',
    body: others.isEmpty
        ? '$name will be deleted, with its homes, recipes, weeks, Shop, '
              'receipts and prices.'
        : 'Your name, your ticks and your place on its meals go. Its '
              'recipes, weeks, Shop and receipts stay with '
              '${_andList(others)}.',
  );
}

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
    container.invalidate(myHouseholdProvider);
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

/// Moves the person to live in [home]. A tap is the whole act: moving back
/// is one more.
Future<void> _move(BuildContext context, Home home) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final host = hostContextOf(context);
  final problem = await runHouseholdChange(
    container,
    (repo) => repo.moveTo(home.id),
  );
  if (problem != null && host.context.mounted) {
    await refuseAnsi(host.context, title: 'Couldn’t move', body: problem);
  }
}

/// Asks whether to leave [household] on the way into another. True to go on.
Future<bool> _confirmLeaving(
  BuildContext context,
  Household household, {
  required String confirm,
}) {
  final words = leavingWords(household);
  return askAnsi(
    context,
    title: words.title,
    body: words.body,
    confirm: confirm,
  );
}

/// Makes a code for the home the person lives in, and shows it.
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
            'Account, the ⋯ by Your homes, then Join another household.',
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

Future<void> _join(BuildContext context, Household household) =>
    showAnsiSheet<void>(
      context: context,
      builder: (context) => _JoinSheet(household: household),
    );

class _JoinSheet extends ConsumerStatefulWidget {
  const _JoinSheet({required this.household});

  /// The household the person leaves by joining another.
  final Household household;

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
    final code = _code;
    if (_busy || code.trim().isEmpty) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final yes = await _confirmLeaving(
      context,
      widget.household,
      confirm: 'Leave and join',
    );
    // Confirmed: the change runs through the container, whatever the sheet
    // has done since.
    if (!yes) return;
    if (mounted) {
      setState(() {
        _busy = true;
        _problem = null;
      });
    }
    final problem = await runHouseholdChange(
      container,
      (repo) => repo.joinHousehold(code),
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
      title: 'Join another household',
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
          _problem ?? 'A code someone in that household made for you.',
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

Future<void> _start(BuildContext context, Household household) =>
    showAnsiSheet<void>(
      context: context,
      builder: (context) => _HomeSheet.start(household: household),
    );

Future<void> _addHome(BuildContext context, {required Home from}) =>
    showAnsiSheet<void>(
      context: context,
      builder: (context) => _HomeSheet.add(from: from),
    );

/// A name and a currency for a new home: the first home of a new household
/// ([_HomeSheet.start]), or another home of this one ([_HomeSheet.add]).
class _HomeSheet extends ConsumerStatefulWidget {
  const _HomeSheet.start({required Household this.household}) : from = null;

  const _HomeSheet.add({required Home this.from}) : household = null;

  /// Set when starting: the household the person leaves.
  final Household? household;

  /// Set when adding: the home it joins the household of, and whose currency
  /// it offers first.
  final Home? from;

  @override
  ConsumerState<_HomeSheet> createState() => _HomeSheetState();
}

class _HomeSheetState extends ConsumerState<_HomeSheet> {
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
  String? _problem;
  bool _busy = false;

  Future<void> _submit() async {
    final name = _name.trim();
    if (_busy || name.isEmpty) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final currency = _currency.code;
    final from = widget.from;
    final leaving = widget.household;
    if (leaving != null) {
      final yes = await _confirmLeaving(
        context,
        leaving,
        confirm: 'Leave and start',
      );
      if (!yes) return;
    }
    if (mounted) {
      setState(() {
        _busy = true;
        _problem = null;
      });
    }
    final problem = await runHouseholdChange(
      container,
      (repo) => from == null
          ? repo.startHousehold(name: name, currency: currency)
          : repo.addHome(name: name, currency: currency, from: from.id),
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
    final adding = widget.from != null;
    return AnsiSheetShell(
      title: adding ? 'Add a home' : 'Start a new household',
      centerTitle: false,
      dismiss: _busy ? AnsiSheetDismiss.none : AnsiSheetDismiss.x,
      scrollable: true,
      children: [
        const SizedBox(height: 8),
        FTextField(
          key: const ValueKey('home-name'),
          autofocus: true,
          hint: adding ? 'Name the home' : 'Name its first home',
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
        const SizedBox(height: 10),
        Text(
          _problem ??
              (adding
                  ? 'The recipes and ingredients are already the '
                        'household’s. Weeks, Shop, receipts and prices start '
                        'empty. You move there.'
                  : 'A fresh household with the starter ingredients. '
                        'Nothing is shared with this one. You move there.'),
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
          child: Text(
            _busy
                ? 'Making it…'
                : adding
                ? 'Add it'
                : 'Start it',
          ),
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
