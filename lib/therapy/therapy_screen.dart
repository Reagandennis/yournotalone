import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../adaptive/dialogs.dart';
import '../adaptive/message.dart';
import '../adaptive/spinner.dart';
import '../billing/session_payments.dart';
import '../brand.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../brand_layout.dart';
import '../design/pillar_figure.dart';
import '../design/sky_header.dart';
import '../home/home_ui.dart';
import '../journal/new_entry.dart';
import '../l10n/l10n.dart';
import '../notifications/notification_permission.dart';
import '../notifications/session_notifications.dart';
import '../support/crisis_screen.dart';
import '../support/faq_screen.dart';
import 'call_screen.dart';
import 'country_picker.dart';
import 'country_signals.dart';
import 'request_flow.dart';
import 'session_format.dart';
import 'server_messages.dart';
import 'session_widgets.dart';
import 'therapy_repository.dart';
import '../engagement/review_prompt.dart';

/// Talk to a real therapist: pay for and request a private session, see
/// who you've been matched with and when, join the video call, and rate it
/// afterwards. Nothing reaches the care team until the session is paid
/// for, so therapists are only booked by people who've committed.
class TherapyScreen extends StatefulWidget {
  const TherapyScreen({
    super.key,
    this.repository,
    this.payments,
    this.notifications,
    this.clock,
    this.readCountrySignals,
    this.embedded = false,
    this.reselected,
  });

  /// Shown as the Therapy tab rather than a page of its own: no bar with a
  /// way back, the tab's title at the top, and room at the end of the list
  /// for the tab bar it runs under.
  final bool embedded;

  /// Fires when the Therapy tab is picked in the shell, so a session
  /// booked or moved since the last look shows up.
  final Listenable? reselected;

  /// Injectable so the booking flow can be exercised without a backend.
  final TherapyRepository? repository;
  final SessionPayments? payments;
  final NotificationPermission? notifications;

  /// Injectable so tests can put "now" anywhere around a session.
  final DateTime Function()? clock;

  /// What the phone knows about where they live, for their price
  /// ([readCountrySignals] in country_signals.dart unless a test says
  /// otherwise).
  final Future<CountrySignals> Function()? readCountrySignals;

  static const routeName = '/therapy';

  /// The route every caller pushes, named so a notification tap can find
  /// the screen if it's already open instead of stacking another.
  static Route<void> route() => MaterialPageRoute(
    settings: const RouteSettings(name: routeName),
    builder: (_) => const TherapyScreen(),
  );

  @override
  State<TherapyScreen> createState() => _TherapyScreenState();
}

class _TherapyScreenState extends State<TherapyScreen> {
  late final _repo = widget.repository ?? TherapyRepository();
  late final _payments = widget.payments ?? SessionPayments(repository: _repo);
  late final _notifications =
      widget.notifications ?? NotificationPermission.instance;

  /// Whether the phone will show our notifications. While a session is on
  /// the way and this is false, the card says so.
  bool _notificationsOn = true;

  List<TherapyRequest>? _requests;
  Map<String, TherapistProfile> _therapists = const {};
  Map<String, int> _myRatings = const {};
  bool _failed = false;
  bool _paying = false;

  /// What a session costs this person, by their country; null until the
  /// first load, when [TherapyPriceQuote.fallback] stands in.
  TherapyPriceQuote? _quote;
  bool _changingCountry = false;

  /// The same, for the request flow, which stays open while it changes.
  final _quoteListenable = ValueNotifier(TherapyPriceQuote.fallback);

  /// Set when a request was just paid for, so notifications are asked for
  /// once the flow has closed.
  bool _justPaid = false;

  /// Whether they've asked to be told when sessions can be paid for by
  /// card, and whether that's being saved now.
  late bool _cardNoticeAsked = _repo.wantsCardNotice;
  bool _askingCardNotice = false;

  Future<void> _askCardNotice() async {
    setState(() => _askingCardNotice = true);
    try {
      await _repo.askForCardNotice(_price.country);
      if (mounted) setState(() => _cardNoticeAsked = true);
    } catch (_) {
      if (mounted) _say(context.l10n.therapyCardNotifyFailed);
    } finally {
      if (mounted) setState(() => _askingCardNotice = false);
    }
  }

  TherapyPriceQuote get _price => _quote ?? TherapyPriceQuote.fallback;

  void _setQuote(TherapyPriceQuote quote) {
    _quote = quote;
    _quoteListenable.value = quote;
  }

  /// Sessions whose Paystack checkout was opened in the last few minutes
  /// (kept by [SessionPayments.pending], so it survives a restart), by when.
  /// Their card offers "Check payment" instead of "Pay": an M-Pesa prompt
  /// approved after the page closed still pays, and paying again would
  /// charge twice. Cleared once a check finds nothing, or the window ends.
  Map<String, DateTime> _awaitingVerification = {};

  bool _isAwaiting(String requestId) {
    final at = _awaitingVerification[requestId];
    return at != null && _payments.pending.isFresh(at);
  }

  /// Bumped by every mark or clear (before and after it's written), so a
  /// refresh that read the pending checkouts before one doesn't put the
  /// older list back.
  int _awaitingChanges = 0;

  /// Treats [requestId] as paid for but unconfirmed, here and on disk.
  /// [at] is when the server says the checkout was opened, if it said.
  Future<void> _markAwaiting(String requestId, {DateTime? at}) async {
    _awaitingChanges++;
    await _payments.pending.mark(requestId, at: at);
    _awaitingChanges++;
    if (!mounted) return;
    setState(
      () => _awaitingVerification = {
        ..._awaitingVerification,
        requestId: at ?? _payments.pending.now(),
      },
    );
  }

  Future<void> _clearAwaiting(String requestId) async {
    _awaitingChanges++;
    await _payments.pending.clear(requestId);
    _awaitingChanges++;
    if (!mounted) return;
    setState(
      () => _awaitingVerification = {
        for (final e in _awaitingVerification.entries)
          if (e.key != requestId) e.key: e.value,
      },
    );
  }

  /// Moves the Join button along as the start time comes and goes.
  Timer? _ticker;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    widget.reselected?.addListener(_catchUp);
    _load();
    // Schedules the reminder for a booked session straight away.
    SessionNotifications.instance.start();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      // Also lets "Pay" come back once a checkout's window has passed.
      if (mounted &&
          ((_requests?.any((r) => r.isConfirmed) ?? false) ||
              _awaitingVerification.isNotEmpty)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    widget.reselected?.removeListener(_catchUp);
    _ticker?.cancel();
    _quoteListenable.dispose();
    super.dispose();
  }

  /// Back on the tab: what's shown stays while it's fetched again, unless
  /// the last try failed and there's nothing to keep.
  void _catchUp() {
    if (!mounted || _paying) return;
    _load(quiet: _requests != null);
  }

  /// [quiet] keeps what's on screen while it refreshes, for after an action.
  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _requests = null;
        _failed = false;
      });
    }
    // Never fails: today's price stands in when it can't be had.
    final quote = loadTherapyPriceQuote(
      _repo,
      readSignals: widget.readCountrySignals ?? readCountrySignals,
    );
    try {
      final requests = await _repo.fetchRequests();
      final therapistIds = [
        for (final r in requests)
          if (r.therapistId != null) r.therapistId!,
      ];
      final therapists = therapistIds.isEmpty
          ? const <String, TherapistProfile>{}
          : await _repo.fetchTherapists(therapistIds);
      final ratings = requests.any((r) => r.isCompleted)
          ? await _repo.fetchMyRatings()
          : const <String, int>{};
      final notificationsOn = await _notifications.isEnabled();
      final price = await quote;
      // Read last, and again if a checkout was marked or cleared while it
      // was read, so this refresh never brings back an older list.
      Map<String, DateTime> awaiting;
      int changes;
      do {
        changes = _awaitingChanges;
        awaiting = await _payments.pending.openedAmong([
          for (final r in requests)
            if (r.needsPayment) r.id,
        ]);
      } while (changes != _awaitingChanges);
      if (!mounted) return;
      setState(() {
        _setQuote(price);
        _awaitingVerification = awaiting;
        _requests = requests;
        _therapists = therapists;
        _myRatings = ratings;
        _notificationsOn = notificationsOn;
        _failed = false;
      });
    } catch (e) {
      if (mounted && !quiet) setState(() => _failed = true);
    }
  }

  void _say(String message) {
    showAppMessage(context, message, replace: true);
  }

  /// Opens the request flow; once a request is paid for, makes sure the
  /// news about it can arrive.
  Future<void> _openRequest() async {
    await Navigator.of(context).push(
      SessionRequestFlow.route(quote: _quoteListenable, onSubmit: _submitForm),
    );
    if (!mounted || !_justPaid) return;
    _justPaid = false;
    // Notifications are how they'll hear about the match and the
    // reminder, so this is the moment to make sure they can arrive.
    await _ensureNotifications();
  }

  /// Saves the request as a draft and goes straight to Paystack. True
  /// closes the flow: the request is on its way, or this screen now shows
  /// it (a payment still being checked, a different price). Leaving the
  /// checkout discards the draft and keeps the flow open, as it was.
  Future<bool> _submitForm(SessionRequestForm form) async {
    try {
      final draft = await _repo.requestSession(
        topic: form.topic,
        availability: form.availability,
        note: form.note,
      );
      if (!mounted) return false;
      // The database priced it (by their country, 0031). If that isn't
      // what the flow said (the price changed while it was open), show
      // the request with its own price here instead of going straight to
      // the checkout.
      if (draft.needsPayment && !_price.matches(draft)) {
        _say(context.l10n.therapyPriceUpdated(draft.priceLabel));
        await _load(quiet: true);
        return true;
      }
      // An account the care team has waived the fee for: the request is
      // already with them, so there's nothing to pay (migration 0023).
      final outcome = draft.needsPayment
          ? await _pay(draft, fromForm: true)
          : SessionPaymentOutcome.paid;
      if (!draft.needsPayment && mounted) {
        _say(context.l10n.therapyRequestNoCharge);
      }
      if (!mounted) return false;
      switch (outcome) {
        case SessionPaymentOutcome.paid:
          _justPaid = true;
          await _load();
          return true;
        case SessionPaymentOutcome.cancelled:
          // Leaving the checkout doesn't mean nothing will be paid: an
          // M-Pesa prompt can still be approved on the phone a minute
          // later, and Paystack pays the draft its checkout was for. So the
          // draft stays, to pay or discard from its card (unpaid drafts are
          // swept after a day), rather than a late payment landing on a
          // cancelled request with nothing booked.
          // (_pay has noted the checkout, so its card offers "Check
          // payment" first.)
          _say(context.l10n.therapyPaymentNotFinished);
          await _load(quiet: true);
          return true;
        case SessionPaymentOutcome.unavailable:
          // The checkout never opened, so nothing can be paid.
          await _discardQuietly(draft);
          return false;
        case SessionPaymentOutcome.pendingVerification:
        case null:
          // Paystack may have taken the money: keep the draft so the
          // payment can be attached to it.
          await _load(quiet: true);
          return true;
      }
    } catch (e) {
      if (!mounted) return false;
      if (e is PostgrestException && e.code == '23514') {
        // A size check: the flow caps the note itself, so this is a stale
        // build or something that isn't the app.
        _say(context.l10n.therapyNoteTooLong);
        return false;
      }
      if (e is PostgrestException &&
          e.code == 'P0001' &&
          e.message.isNotEmpty) {
        // The database refused with a reason written for people: a
        // request already open, or too many in a day. If it's an open
        // request we hadn't seen, this screen shows it.
        _say(serverMessage(context.l10n, e));
        await _load(quiet: true);
        return true;
      }
      _say(errorMessage(e, context.l10n.therapyRequestSendFailed));
      return false;
    }
  }

  /// Lets someone say where they live, which sets their prices. Hidden
  /// once they've paid for a session; the database has the last word.
  Future<void> _changeCountry() async {
    final current = _price.country;
    final picked = await showPriceCountryPicker(context, selected: current);
    if (picked == null || picked == current || !mounted) return;
    setState(() => _changingCountry = true);
    try {
      final quote = await _repo.setPriceCountry(picked);
      if (mounted) setState(() => _setQuote(quote));
    } catch (e) {
      if (!mounted) return;
      if (e is PostgrestException &&
          e.code == 'P0001' &&
          e.message.isNotEmpty) {
        // Their country is fixed since they paid for a session, said in
        // plain words. Refreshing takes the Change button away.
        _say(serverMessage(context.l10n, e));
        final quote = await _repo.fetchPriceQuote();
        if (mounted) setState(() => _setQuote(quote));
      } else {
        _say(errorMessage(e, context.l10n.therapyPriceCountryFailed));
      }
    } finally {
      if (mounted) setState(() => _changingCountry = false);
    }
  }

  /// Asks for notification permission if we never have, or shows where to
  /// turn it on if it was refused — then starts watching for session news.
  Future<void> _ensureNotifications() async {
    final on = await _notifications.ensure(
      context,
      reason: NotificationReasons.session,
    );
    unawaited(SessionNotifications.instance.start());
    if (mounted) setState(() => _notificationsOn = on);
  }

  /// Drops a draft nobody paid for, without ceremony.
  Future<void> _discardQuietly(TherapyRequest draft) async {
    try {
      await _repo.cancelRequest(draft.id);
    } catch (_) {
      // The sweep cancels unpaid drafts after a day anyway.
    }
    if (mounted) await _load(quiet: true);
  }

  Future<void> _cancel(TherapyRequest request) async {
    final l10n = context.l10n;
    // A checkout opened in the last few minutes may still be paid.
    final checkoutOpen = _isAwaiting(request.id);
    // Only money actually taken is refunded: a waived or free session, or
    // one still unpaid, has nothing to give back.
    final charged = request.paymentStatus == 'paid';
    final (title, body, action) = request.isAwaitingPayment
        ? (
            l10n.therapyDiscardTitle,
            checkoutOpen
                ? l10n.therapyDiscardPendingBody
                : l10n.therapyDiscardBody,
            l10n.therapyDiscardAction,
          )
        : request.isConfirmed
        ? (
            l10n.therapyCancelSessionTitle,
            charged
                ? l10n.therapyCancelSessionBody(request.priceLabel)
                : l10n.therapyCancelSessionBodyNoCharge,
            l10n.therapyCancelSessionAction,
          )
        : (
            l10n.therapyCancelRequestTitle,
            charged
                ? l10n.therapyCancelRequestBody(request.priceLabel)
                : l10n.therapyCancelRequestBodyNoCharge,
            l10n.therapyCancelRequestAction,
          );
    final confirmed = await confirmAction(
      context,
      title: title,
      body: body,
      cancelLabel: l10n.therapyKeepIt,
      confirmLabel: action,
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      // A payment may have arrived since: an M-Pesa prompt approved after
      // the checkout closed. Then it's kept, not thrown away.
      if (request.isAwaitingPayment && request.needsPayment) {
        final bool paid;
        try {
          paid = await _payments.isPaid(request);
        } catch (e) {
          if (e is SessionAccessException && e.code == 'payment_in_progress') {
            // Nothing paid yet, but a checkout still may be: the draft
            // stays for it.
            await _markAwaiting(request.id, at: e.openedAt);
            if (mounted) _say(e.message);
            return;
          }
          // Can't tell. Within a checkout's window a payment may be on its
          // way, so the draft stays rather than a payment landing on a
          // discarded request; otherwise there's nothing to lose.
          if (checkoutOpen) {
            if (mounted) _say(l10n.therapyDiscardCheckFailed);
            return;
          }
          await _repo.cancelRequest(request.id);
          await _payments.pending.clear(request.id);
          unawaited(SessionNotifications.instance.start());
          await _load();
          return;
        }
        if (paid) {
          unawaited(SessionNotifications.instance.start());
          if (!mounted) return;
          _say(l10n.therapyPaymentFoundRequest);
          await _load(quiet: true);
          return;
        }
      }
      await _repo.cancelRequest(request.id);
      await _payments.pending.clear(request.id);
      // The phone's reminder for it goes, and the news is collected.
      unawaited(SessionNotifications.instance.start());
      await _load();
    } catch (e) {
      if (!mounted) return;
      if (e is PostgrestException &&
          e.code == 'P0001' &&
          e.message.isNotEmpty) {
        // The session started while this screen was open, so the database
        // said no in plain words.
        _say(serverMessage(context.l10n, e));
        await _load(quiet: true);
      } else {
        _say(errorMessage(e, l10n.therapyCancelFailed));
      }
    }
  }

  /// Takes the payment for [request]. Returns the outcome, or null when
  /// the attempt failed before an outcome was known. [fromForm] leaves
  /// the reload to the caller.
  Future<SessionPaymentOutcome?> _pay(
    TherapyRequest request, {
    bool fromForm = false,
  }) async {
    setState(() => _paying = true);
    try {
      final outcome = await _payments.pay(
        request,
        waitForCheckout: _waitForCheckout,
      );
      if (!mounted) return outcome;
      switch (outcome) {
        case SessionPaymentOutcome.paid:
          _say(
            request.isAwaitingPayment
                ? context.l10n.therapyPaymentReceivedRequest
                : context.l10n.therapyPaymentReceived,
          );
          // A booked session's reminder goes on the phone straight away.
          unawaited(SessionNotifications.instance.start());
          if (!fromForm) await _load(quiet: true);
        case SessionPaymentOutcome.pendingVerification:
          await _markAwaiting(request.id);
          if (!mounted) return outcome;
          _say(context.l10n.therapyPaymentPending);
          if (!fromForm) await _load(quiet: true);
        case SessionPaymentOutcome.unavailable:
          _say(context.l10n.therapyPaymentUnavailable);
        case SessionPaymentOutcome.cancelled:
          // Closing the page isn't proof nothing was paid: an M-Pesa prompt
          // can be approved minutes later. "Check payment" stands in for
          // "Pay" for a while, so it isn't paid for twice. (The form says
          // so itself.)
          await _markAwaiting(request.id);
          if (!mounted) return outcome;
          if (!fromForm) _say(context.l10n.therapyPaymentPending);
      }
      return outcome;
    } catch (e) {
      if (!mounted) return null;
      if (e is SessionAccessException && e.code == 'payment_in_progress') {
        // The server won't open a second checkout while the last one may
        // still be paid: wait for that one, from when it was opened.
        await _markAwaiting(request.id, at: e.openedAt);
        if (!mounted) return null;
        _say(e.message);
        return null;
      }
      final message = e is SessionAccessException
          ? e.message
          : errorMessage(e, context.l10n.therapyPaymentFailed);
      _say(message);
      return null;
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  /// Shown over the screen while Paystack's page is open, until the
  /// payment is found or the person gives up.
  Future<bool> _waitForCheckout(Future<bool> Function() checkPaid) async {
    final paid = context.isCupertino
        ? await showCupertinoDialog<bool>(
            context: context,
            builder: (_) => _CheckoutWaitDialog(checkPaid: checkPaid),
          )
        : await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (_) => _CheckoutWaitDialog(checkPaid: checkPaid),
          );
    return paid ?? false;
  }

  Future<void> _checkPayment(TherapyRequest request) async {
    setState(() => _paying = true);
    try {
      await _repo.confirmPayment(request.id);
      await _clearAwaiting(request.id);
      unawaited(SessionNotifications.instance.start());
      if (!mounted) return;
      _say(
        request.isAwaitingPayment
            ? context.l10n.therapyPaymentFoundRequest
            : context.l10n.therapyPaymentFound,
      );
      await _load(quiet: true);
    } on SessionAccessException catch (e) {
      // The server has looked and there's nothing to attach, so paying is
      // back on the table — unless a checkout may still be paid, which
      // keeps "Check payment" up.
      if (e.code == 'no_payment_found') await _clearAwaiting(request.id);
      if (e.code == 'payment_in_progress') {
        await _markAwaiting(request.id, at: e.openedAt);
      }
      if (mounted) _say(e.message);
    } catch (e) {
      if (mounted) {
        _say(errorMessage(e, context.l10n.therapyCheckFailed));
      }
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  Future<void> _join(TherapyRequest request) async {
    final therapist = _therapists[request.therapistId];
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: CallScreen.routeName),
        builder: (_) => CallScreen(
          counterpartName:
              therapist?.fullName ?? context.l10n.therapyYourTherapist,
          connect: () => _repo.joinSession(request.id),
        ),
      ),
    );
    if (mounted) await _load(quiet: true);
  }

  Future<void> _rate(TherapyRequest request) async {
    var given = 0;
    final therapist = _therapists[request.therapistId];
    final l10n = context.l10n;
    final saved = await showSessionRatingSheet(
      context,
      title: l10n.therapyRateTitle,
      subtitle: therapist == null
          ? l10n.therapyRateSubtitle
          : l10n.therapyRateSubtitleNamed(therapist.firstName),
      commentLabel: l10n.therapyRateComment,
      initialRating: _myRatings[request.id] ?? 0,
      onSubmit: (rating, comment) {
        given = rating;
        return _repo.rateSession(request.id, rating: rating, comment: comment);
      },
      describeError: (e) => errorMessage(e, l10n.therapyRateFailed),
    );
    if (saved == true && mounted) {
      _say(l10n.therapyRateThanks);
      if (given >= 4) {
        unawaited(ReviewPrompt.instance.goodMoment(GoodMoment.goodSession));
      }
      await _load(quiet: true);
    }
  }

  Future<void> _showCompleted(TherapyRequest request) async {
    final c = context.brand;
    final l10n = context.l10n;
    final therapist = _therapists[request.therapistId];
    final rating = _myRatings[request.id];
    final when = request.scheduledAt ?? request.createdAt;
    final topic = therapyTopicLabel(l10n, request.topic);
    final wantsRating = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  TherapistAvatar(
                    name: therapist?.fullName ?? topic,
                    photoUrl: therapist?.photoUrl,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          therapist?.fullName ?? topic,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                        Text(
                          formatDateTime(when),
                          style: TextStyle(fontSize: 13, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text(
                therapist == null
                    ? l10n.therapyNotesFromTherapist
                    : l10n.therapyNotesFrom(therapist.firstName),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 6),
              SelectableText(
                request.clientSummary ?? l10n.therapyNoNotes,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.6,
                  color: request.clientSummary == null ? c.textMuted : c.ink,
                ),
              ),
              const SizedBox(height: 24),
              if (rating == null)
                ElevatedButton(
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                  child: Text(l10n.therapyRateSession),
                )
              else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${l10n.therapyYouRatedIt}  ',
                      style: TextStyle(fontSize: 13, color: c.textMuted),
                    ),
                    StarRow(rating: rating.toDouble(), size: 18),
                  ],
                ),
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                  child: Text(l10n.therapyChangeRating),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (wantsRating == true && mounted) await _rate(request);
  }

  /// Three steps, so nobody has to guess what happens after they tap.
  Widget _howItWorks() {
    final t = context.type;
    final l10n = context.l10n;
    final steps = [
      (
        Icons.tune_rounded,
        l10n.therapyStepPayTitle,
        l10n.therapyStepPayDetail(_price.priceLabel),
      ),
      (
        Icons.mark_email_read_rounded,
        l10n.therapyStepMatchTitle,
        l10n.therapyStepMatchDetail,
      ),
      (
        Icons.videocam_rounded,
        l10n.therapyStepTalkTitle,
        l10n.therapyStepTalkDetail,
      ),
    ];
    return PlainCard(
      child: Column(
        children: [
          for (final (index, (icon, title, detail)) in steps.indexed)
            Padding(
              padding: EdgeInsets.only(
                bottom: index == steps.length - 1 ? 0 : Space.l,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconHolder(icon: icon, size: 36),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.therapyStepNumbered(index + 1, title),
                          style: t.heading.copyWith(fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(detail, style: t.caption.copyWith(fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The questions people actually have before they ask for help.
  Widget _reassurance() {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final points = [
      (
        Icons.verified_user_rounded,
        l10n.therapyPointLicensedTitle,
        l10n.therapyPointLicensedDetail,
      ),
      (
        Icons.lock_rounded,
        l10n.therapyPointPrivateTitle,
        l10n.therapyPointPrivateDetail,
      ),
      (
        Icons.event_available_rounded,
        l10n.therapyPointOneAtATimeTitle,
        l10n.therapyPointOneAtATimeDetail,
      ),
    ];
    return PlainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, (icon, title, detail)) in points.indexed)
            Padding(
              padding: EdgeInsets.only(
                bottom: index == points.length - 1 ? 0 : Space.l,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(icon, size: 18, color: c.ink),
                  ),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: t.heading.copyWith(fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(detail, style: t.caption.copyWith(fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The offer, plainly: what a session is, what it costs where they
  /// live, and one button to ask for one. Where a session can't be paid
  /// for yet, it says so instead ([_cardSoon]).
  Widget _requestCard() {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final quote = _price;
    return PlainCard(
      padding: const EdgeInsets.fromLTRB(
        Space.page,
        Space.page,
        Space.page,
        18,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.therapyPricePerSession(quote.priceLabel), style: t.title),
          const SizedBox(height: 4),
          Text(
            l10n.therapySessionWhat,
            style: t.body.copyWith(fontSize: 15, color: c.textMuted),
          ),
          const SizedBox(height: 6),
          PriceCountryLine(
            quote: quote,
            onChange: _changeCountry,
            changing: _changingCountry,
          ),
          const SizedBox(height: 14),
          if (canPayForTherapyIn(quote.country)) ...[
            ElevatedButton(
              onPressed: _changingCountry ? null : _openRequest,
              child: Text(l10n.therapyRequestCta),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.therapyPaysVia(l10n.therapyPaymentMethods),
              style: t.caption,
            ),
          ] else
            _cardSoon(),
        ],
      ),
    );
  }

  /// Where the only ways to pay aren't in use: that card payment is
  /// coming, a way to be told when, and a way through for someone who can
  /// pay with mobile money after all.
  Widget _cardSoon() {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final methods = l10n.therapyPaymentMethods;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.ink.withValues(alpha: c.isDark ? 0.10 : 0.05),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.credit_card_rounded, size: 20, color: c.ink),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.therapyCardSoonTitle,
                      style: t.heading.copyWith(fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.therapyCardSoonBody(methods),
                      style: t.caption.copyWith(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_cardNoticeAsked)
          Row(
            children: [
              Icon(Icons.check_circle_rounded, size: 20, color: c.green),
              const SizedBox(width: Space.s),
              Expanded(
                child: Text(
                  l10n.therapyCardNotifyDone,
                  style: t.label.copyWith(color: c.ink),
                ),
              ),
            ],
          )
        else
          ElevatedButton(
            onPressed: _askingCardNotice ? null : _askCardNotice,
            child: Text(l10n.therapyCardNotifyCta),
          ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: _changingCountry ? null : _openRequest,
          child: Text(l10n.therapyCardHaveMobileMoney(methods)),
        ),
      ],
    );
  }

  /// Before a booked session: somewhere to gather what they want to say.
  Widget _prepTile() => PlainTile(
    icon: Icons.edit_note_rounded,
    title: context.l10n.homeBeforeSessionTitle,
    subtitle: context.l10n.homeBeforeSessionSub,
    onTap: () => openNewJournalEntry(
      context,
      title: context.l10n.homeBeforeSessionJournalTitle,
      content: context.l10n.homeBeforeSessionJournalSeed,
    ),
  );

  Widget _detailRow(IconData icon, String text) {
    final c = context.brand;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: c.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: c.ink, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }

  String _priceLine(TherapyRequest request) {
    final l10n = context.l10n;
    if (request.isFreeSession) return l10n.therapyPriceFirstFree;
    return switch (request.paymentStatus) {
      'paid' => l10n.therapyPricePaid(request.priceLabel),
      'waived' => l10n.therapyPriceWaived,
      _ when request.isAwaitingPayment => l10n.therapyPriceToSend(
        request.priceLabel,
      ),
      _ => l10n.therapyPriceNeeded(request.priceLabel),
    };
  }

  Widget _activeCard(TherapyRequest request) {
    final c = context.brand;
    final therapist = _therapists[request.therapistId];
    final confirmed = request.isConfirmed;
    final l10n = context.l10n;
    final (title, detail) = request.isAwaitingPayment
        ? (l10n.therapyAlmostThereTitle, l10n.therapyAlmostThereDetail)
        : !confirmed
        ? (l10n.therapyReceivedTitle, l10n.therapyReceivedDetail)
        : request.needsPayment
        ? (l10n.therapyMatchedTitle, l10n.therapyMatchedDetail)
        : (l10n.therapyConfirmedTitle, l10n.therapyConfirmedDetail);
    final t = context.type;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: t.title),
          const SizedBox(height: 4),
          Text(
            detail,
            style: t.body.copyWith(fontSize: 15, color: c.textMuted),
          ),
          if (request.isActive && !_notificationsOn) ...[
            const SizedBox(height: 14),
            NotificationsOffBanner(
              message: confirmed
                  ? l10n.therapyNotificationsOffReminder
                  : l10n.therapyNotificationsOffMatch,
              reason: NotificationReasons.session,
              permission: _notifications,
              onChanged: (on) {
                if (mounted) setState(() => _notificationsOn = on);
              },
            ),
          ],
          if (therapist != null) ...[
            const SizedBox(height: 14),
            TherapistCard(profile: therapist),
          ],
          const SizedBox(height: 6),
          if (confirmed && request.scheduledAt != null)
            _detailRow(
              Icons.schedule_rounded,
              l10n.therapyWhenAndLength(
                formatDateTime(request.scheduledAt!),
                request.durationMinutes,
              ),
            ),
          _detailRow(
            Icons.chat_bubble_outline_rounded,
            therapyTopicLabel(l10n, request.topic),
          ),
          if (!confirmed && request.availability.isNotEmpty)
            _detailRow(
              Icons.calendar_month_rounded,
              [
                for (final slot in request.availability)
                  therapySlotLabel(l10n, slot),
              ].join(' · '),
            ),
          _detailRow(
            request.isFreeSession
                ? Icons.favorite_rounded
                : Icons.payments_outlined,
            _priceLine(request),
          ),
          // Once the call window has closed there's nothing left to pay for:
          // the server cancels an unpaid session within a couple of hours.
          if (request.needsPayment && !request.hasElapsedAt(_now())) ...[
            const SizedBox(height: 16),
            _paymentBox(request),
          ],
          if (confirmed) ...[const SizedBox(height: 16), _joinSection(request)],
          if (request.canCancelAt(_now())) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _cancel(request),
                style: TextButton.styleFrom(foregroundColor: c.red),
                child: Text(
                  request.isAwaitingPayment
                      ? l10n.therapyDiscardAction
                      : confirmed
                      ? l10n.therapyCancelSessionAction
                      : l10n.therapyCancelRequestAction,
                ),
              ),
            ),
          ] else if (request.isActive) ...[
            const SizedBox(height: 12),
            Text(
              l10n.therapyLateCancelNote,
              style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.5),
            ),
          ],
        ],
      ),
    );
  }

  Widget _paymentBox(TherapyRequest request) {
    final c = context.brand;
    final awaiting = _isAwaiting(request.id);
    final l10n = context.l10n;
    final methods = l10n.therapyPaymentMethods;
    final spinner = const SizedBox(
      width: 22,
      height: 22,
      child: AppSpinner(strokeWidth: 2.4, color: Colors.white),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            awaiting
                ? l10n.therapyPaymentCheckingTitle
                : request.isAwaitingPayment
                ? l10n.therapyPayToSend(request.priceLabel)
                : l10n.therapyPayToConfirm(request.priceLabel),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            awaiting
                ? l10n.therapyPaymentCheckingDetail(methods)
                : request.isAwaitingPayment
                ? l10n.therapyPayDetailRequest(
                    methods,
                    request.chargeLabel,
                    l10n.therapyCancellationPolicy,
                  )
                : l10n.therapyPayDetailSession(methods, request.chargeLabel),
            style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.45),
          ),
          const SizedBox(height: 14),
          if (awaiting)
            ElevatedButton(
              onPressed: _paying ? null : () => _checkPayment(request),
              child: _paying ? spinner : Text(l10n.therapyCheckPayment),
            )
          else ...[
            ElevatedButton(
              onPressed: _paying ? null : () => _pay(request),
              child: _paying
                  ? spinner
                  : Text(l10n.therapyPayPrice(request.priceLabel)),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _paying ? null : () => _checkPayment(request),
              child: Text(l10n.therapyAlreadyPaid),
            ),
          ],
        ],
      ),
    );
  }

  Widget _joinSection(TherapyRequest request) {
    final c = context.brand;
    final state = request.joinStateAt(_now());
    final ready = state == JoinState.open && !request.needsPayment;
    final l10n = context.l10n;
    final hint = switch (state) {
      JoinState.tooEarly => l10n.therapyJoinOpensSoon,
      JoinState.over when request.needsPayment => l10n.therapyJoinOverUnpaid,
      JoinState.over => l10n.therapyJoinOver,
      _ when request.needsPayment => l10n.therapyJoinNeedsPayment,
      _ => l10n.therapyJoinReady,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton.icon(
          onPressed: ready ? () => _join(request) : null,
          icon: const Icon(Icons.videocam_rounded),
          label: Text(l10n.therapyJoinSession),
        ),
        const SizedBox(height: 8),
        Text(
          hint,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.45),
        ),
      ],
    );
  }

  Widget _pastRow(TherapyRequest request) {
    final c = context.brand;
    // A missed session has no note to read and nothing fair to rate.
    final completed = request.isCompleted && !request.wasMissed;
    final therapist = _therapists[request.therapistId];
    final rating = _myRatings[request.id];
    final when = request.scheduledAt ?? request.createdAt;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: c.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: completed ? () => _showCompleted(request) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        therapyTopicLabel(l10n, request.topic),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        therapist == null
                            ? formatDate(when)
                            : l10n.therapyPastWithTherapist(
                                therapist.fullName,
                                formatDate(when),
                              ),
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (!completed)
                  Text(
                    sessionOutcomeLabel(request),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                    ),
                  )
                else if (rating != null)
                  StarRow(rating: rating.toDouble())
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: c.tint(Pillars.blue, 0.08),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      l10n.therapyRate,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.blue,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final requests = _requests;
    final content = _failed
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.therapyLoadFailed,
                  style: TextStyle(fontSize: 15, color: c.textMuted),
                ),
                const SizedBox(height: 10),
                TextButton(onPressed: _load, child: Text(l10n.commonTryAgain)),
              ],
            ),
          )
        : requests == null
        ? const Center(child: AppSpinner())
        : ReadableWidth(child: _body(requests));
    // Once it has loaded, the page has a sky of its own that runs up behind
    // the status bar (except on a wide screen, where it is a banner).
    final ready = !_failed && requests != null;
    final body = SafeArea(
      top: !ready || SkyPage.isBanner(context, kReadableMaxWidth),
      bottom: false,
      child: content,
    );
    // As a tab, the shell is the page and has the bar.
    if (widget.embedded) return body;
    return Scaffold(
      appBar: ready
          ? null
          : AppBar(
              title: Text(l10n.therapyTitle),
              backgroundColor: Colors.transparent,
            ),
      body: body,
    );
  }

  Widget _body(List<TherapyRequest> requests) {
    final c = context.brand;
    final l10n = context.l10n;
    final active = requests.where((r) => r.isCurrent).firstOrNull;
    // A draft that was discarded or expired never went anywhere; listing
    // it as a past session would only puzzle people.
    final past = [
      ...requests.where((r) => !r.isCurrent && r.submittedAt != null),
    ];
    final t = context.type;
    final banner = SkyPage.isBanner(context, kReadableMaxWidth);
    final sky = Sky.of(context.tone(Pillar.meditate), c);
    // A first visit gets two of them side by side and what this is; someone
    // who has asked, or had a session, knows, and gets a short page top.
    final header = active == null && past.isEmpty
        ? SkyHeader(
            sky: sky,
            back: !widget.embedded,
            eyebrow: l10n.shellTabTherapy,
            title: l10n.therapyHeadline,
            stage: const [Pillar.journal, Pillar.meditate],
            stageWidth: 108,
            banner: banner,
          )
        : SkyHeader(
            sky: sky,
            back: !widget.embedded,
            title: l10n.shellTabTherapy,
            friend: Pillar.journal,
            figure: 100,
            banner: banner,
          );
    final children = <Widget>[
      if (active != null) ...[
        // Where the request is, then the session itself.
        _StatusLine(request: active),
        const SizedBox(height: Space.l),
        _activeCard(active),
        if (active.isConfirmed) ...[
          const SizedBox(height: Space.m),
          _prepTile(),
        ],
      ] else ...[
        if (past.isEmpty) ...[
          Text(l10n.therapyIntro, style: t.body.copyWith(color: c.textMuted)),
          const SizedBox(height: Space.xl),
        ],
        _requestCard(),
        const SizedBox(height: Space.xl),
        SectionTitle(l10n.therapyHowTitle),
        const SizedBox(height: Space.m),
        _howItWorks(),
      ],
      if (past.isNotEmpty) ...[
        const SizedBox(height: Space.xl),
        SectionTitle(l10n.therapyPastSessions),
        const SizedBox(height: Space.m),
        for (final request in past) _pastRow(request),
      ],
      if (active == null) ...[
        const SizedBox(height: Space.xl),
        SectionTitle(
          l10n.therapyQuestionsTitle,
          action: l10n.therapyQuestionsAll,
          onAction: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const FaqScreen())),
        ),
        const SizedBox(height: Space.m),
        _reassurance(),
      ],
      const SizedBox(height: Space.xl),
      CrisisFooter(trailing: l10n.therapyCrisisTrailing),
    ];
    // As a tab the list runs on under the tab bar, whose height is the
    // bottom padding it sees.
    final slivers = SkyPage.slivers(
      context,
      banner: banner,
      header: header,
      padding: EdgeInsets.fromLTRB(
        Space.page,
        Space.l,
        Space.page,
        widget.embedded ? Space.xl : 28,
      ),
      children: children,
    );
    // iPhone: iOS's pull-to-refresh, its spinner drawn above the list as it
    // comes down. Android keeps Material's ring.
    if (context.isCupertino) {
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: () => _load(quiet: true)),
          ...slivers,
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(quiet: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: slivers,
      ),
    );
  }
}

/// While Paystack's page is open: checks for the payment every few seconds
/// and as soon as the app comes back to the front, and closes itself once
/// it's found. "Cancel" gives up; the draft is discarded only if one last
/// check still finds nothing.
class _CheckoutWaitDialog extends StatefulWidget {
  const _CheckoutWaitDialog({required this.checkPaid});

  final Future<bool> Function() checkPaid;

  @override
  State<_CheckoutWaitDialog> createState() => _CheckoutWaitDialogState();
}

class _CheckoutWaitDialogState extends State<_CheckoutWaitDialog> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;
  bool _checking = false;
  bool _notFoundYet = false;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _check());
    _lifecycle = AppLifecycleListener(onResume: _check);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check({bool asked = false}) async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final paid = await widget.checkPaid();
      if (!mounted) return;
      if (paid) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _offline = false;
        if (asked) _notFoundYet = true;
      });
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final hint = _offline
        ? l10n.therapyCheckoutOffline
        : _notFoundYet
        ? l10n.therapyCheckoutNotFound
        : l10n.therapyCheckoutHint(l10n.therapyPaymentMethods);
    if (context.isCupertino) {
      return CupertinoAlertDialog(
        title: Text(l10n.therapyCheckoutTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            const CupertinoActivityIndicator(),
            const SizedBox(height: 12),
            Text(hint),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: _checking ? null : () => _check(asked: true),
            child: Text(l10n.therapyIvePaid),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(l10n.therapyCheckoutTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LinearProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            hint,
            style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.45),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          onPressed: _checking ? null : () => _check(asked: true),
          child: Text(l10n.therapyIvePaid),
        ),
      ],
    );
  }
}

/// Where a request is on its way to a session: Requested, Matched,
/// Scheduled. A step is done once it has happened; the next one is marked
/// as the one being waited for.
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.request});

  final TherapyRequest request;

  /// How many of the three steps have happened.
  int get _done => request.isAwaitingPayment
      ? 0
      : !request.isConfirmed
      ? 1
      : request.needsPayment
      ? 2
      : 3;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final names = [
      l10n.therapyStatusRequested,
      l10n.therapyStatusMatched,
      l10n.therapyStatusScheduled,
    ];
    final done = _done;
    // What a screen reader says: the step reached, or the one waited for.
    final at = done.clamp(1, names.length);
    return Semantics(
      container: true,
      label: l10n.therapyStatusStep(at, names.length, names[at - 1]),
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, name) in names.indexed)
              Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 2,
                            color: index == 0
                                ? Colors.transparent
                                : index <= done
                                ? c.ink
                                : c.border,
                          ),
                        ),
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: index < done ? c.ink : c.card,
                            border: Border.all(
                              color: index <= done ? c.ink : c.border,
                              width: 2,
                            ),
                          ),
                          child: index < done
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: c.onInk,
                                )
                              : null,
                        ),
                        Expanded(
                          child: Container(
                            height: 2,
                            color: index == names.length - 1
                                ? Colors.transparent
                                : index < done
                                ? c.ink
                                : c.border,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: t.caption.copyWith(
                        fontWeight: index <= done
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: index <= done ? c.ink : c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
