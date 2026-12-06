import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/chat/models/chat_message.dart';
import 'package:swimming_school_app/shared/widgets/chat_date_divider.dart';

class PasswordRecoveryScreen extends ConsumerStatefulWidget {
  final String initialLogin;

  const PasswordRecoveryScreen({
    super.key,
    this.initialLogin = '',
  });

  @override
  ConsumerState<PasswordRecoveryScreen> createState() =>
      _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState
    extends ConsumerState<PasswordRecoveryScreen> {
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _identifierController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String _dialogId = '';
  bool _isInit = false;
  bool _isSending = false;
  String? _authInitError;

  @override
  void initState() {
    super.initState();
    _identifierController.text = widget.initialLogin.trim();
    _initDialogId();
  }

  Future<bool> _ensureRecoveryAuth(SharedPreferences prefs) async {
    try {
      if (Firebase.apps.isEmpty) {
        _authInitError = 'Firebase unavailable';
        return false;
      }
      if (FirebaseAuth.instance.currentUser != null) {
        return true;
      }
      final storedGuestUid = prefs.getString('password_recovery_guest_uid');
      try {
        final guestUid = await AuthGatewayClient.ensureRecoveryGuestSession(
          existingGuestUid: storedGuestUid,
        );
        if (guestUid != null && guestUid.trim().isNotEmpty) {
          await prefs.setString('password_recovery_guest_uid', guestUid.trim());
        }
        if (FirebaseAuth.instance.currentUser != null) {
          return true;
        }
      } catch (gatewayErr) {
        debugPrint('Recovery guest token fallback: $gatewayErr');
      }
      await FirebaseAuth.instance.signInAnonymously();
      return FirebaseAuth.instance.currentUser != null;
    } catch (e) {
      _authInitError = '$e';
      return false;
    }
  }

  Future<void> _initDialogId() async {
    if (mounted && _isInit) {
      setState(() {
        _isInit = false;
        _authInitError = null;
      });
    } else {
      _authInitError = null;
    }

    final prefs = await SharedPreferences.getInstance();
    final authed = await _ensureRecoveryAuth(prefs);
    final authUid = Firebase.apps.isNotEmpty
        ? FirebaseAuth.instance.currentUser?.uid
        : null;
    if (!authed || authUid == null || authUid.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _authInitError ??= 'chat_unavailable';
          _isInit = true;
        });
      }
      return;
    }

    final resolvedDialogId = 'recovery_${authUid.trim()}';
    await prefs.setString('password_recovery_dialog_id', resolvedDialogId);

    if (mounted) {
      setState(() {
        _dialogId = resolvedDialogId;
        _authInitError = null;
        _isInit = true;
      });

      // Mark messages as read by client
      ref.read(chatRepositoryProvider).markMessagesAsRead(_dialogId, isAdmin: false);

      // If user had a prefilled login, prepare a helpful opening draft message if input is empty
      if (widget.initialLogin.trim().isNotEmpty && _messageController.text.isEmpty) {
        _messageController.text = 'auth.recovery_prefill_msg'.tr(args: [widget.initialLogin.trim()]);
      }
    }
  }

  String _t(
    String key, {
    required String uk,
    required String en,
    required String de,
    required String ru,
  }) {
    final res = key.tr();
    if (res != key && !res.startsWith('auth.')) {
      return res;
    }
    try {
      final lang = context.locale.languageCode;
      switch (lang) {
        case 'en':
          return en;
        case 'de':
          return de;
        case 'ru':
          return ru;
        case 'uk':
        default:
          return uk;
      }
    } catch (_) {
      return uk;
    }
  }

  Future<void> _sendMessage([String? overrideText]) async {
    final text = (overrideText ?? _messageController.text).trim();
    if (text.isEmpty || _dialogId.isEmpty) return;

    final clientIdentifier = _identifierController.text.trim().isNotEmpty
        ? _identifierController.text.trim()
        : (widget.initialLogin.trim().isNotEmpty
            ? widget.initialLogin.trim()
            : 'auth.client_fallback'.tr());

    setState(() => _isSending = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final ready = await _ensureRecoveryAuth(prefs);
      if (!ready) {
        throw Exception(_authInitError ?? 'Session unavailable');
      }
      final repo = ref.read(chatRepositoryProvider);
      await repo.sendMessage(
        dialogId: _dialogId,
        clientId: _dialogId,
        clientName: '🔑 ${'auth.password_recovery_title'.tr()}: $clientIdentifier',
        clientAvatar: '',
        senderId: _dialogId, // sender is client
        clientRole: 'recovery',
        text: text,
      );

      if (overrideText == null) {
        _messageController.clear();
      }

      Future.delayed(const Duration(milliseconds: 100), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('auth.send_error'.tr(args: ['$e'])),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _identifierController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Subscribe directly to EasyLocalization and Localizations scope so route rebuilds immediately on locale changes
    final _ = (context.locale, Localizations.maybeLocaleOf(context));
    final isDark = ref.watch(appThemeControllerProvider).isDark;
    final accentColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF030D1B) : const Color(0xFFF0F9FF),
      body: Stack(
        children: [
          const AnimatedWaterBackground(),
          const Positioned.fill(child: WaterParticles()),
          SafeArea(
            child: Column(
              children: [
                _buildHeader(isDark, accentColor),
                _buildInfoCard(isDark, accentColor),
                Expanded(
                  child: !_isInit
                      ? Center(
                          child: CircularProgressIndicator(
                            color: accentColor,
                          ),
                        )
                      : (_authInitError != null || _dialogId.isEmpty)
                          ? _buildChatErrorState(isDark, accentColor)
                          : _buildMessagesStream(isDark, accentColor),
                ),
                _buildInputArea(isDark, accentColor),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isDark, Color accentColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0A1828).withValues(alpha: 0.85)
            : Colors.white.withValues(alpha: 0.90),
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                : const Color(0xFFBAE6FD),
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Back button
          IconButton(
            icon: Icon(
              LucideIcons.arrowLeft,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              size: 20,
            ),
            style: IconButton.styleFrom(
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFF1F5F9),
              padding: const EdgeInsets.all(8),
              minimumSize: const Size(40, 40),
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop();
            },
          ),
          const SizedBox(width: 12),

          // Key badge & Title column
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF38BDF8),
                        Color(0xFF0288D1),
                      ],
                    ),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.6),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      LucideIcons.keyRound,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _t(
                            'auth.password_recovery_title',
                            uk: 'Відновлення пароля',
                            en: 'Password Recovery',
                            de: 'Passwort-Wiederherstellung',
                            ru: 'Восстановление пароля',
                          ),
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF10B981),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0xFF10B981),
                                  blurRadius: 5,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _t(
                                'auth.admin_support_subtitle',
                                uk: 'Чат з адміністратором',
                                en: 'Chat with Admin',
                                de: 'Chat mit Admin',
                                ru: 'Чат с администратором',
                              ),
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.70)
                                    : const Color(0xFF475569),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildInfoCard(bool isDark, Color accentColor) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0A223D).withValues(alpha: 0.7)
            : Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
              : const Color(0xFFBAE6FD),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.info,
                color: accentColor,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _t(
                    'auth.recovery_info_card',
                    uk: 'Вкажіть ваш телефон, Email або ПІБ. Адміністратор перевірить профіль і надішле вам логін або відновить пароль прямо сюди.',
                    en: 'Provide your phone, email, or full name. The administrator will verify your profile and send login credentials right here.',
                    de: 'Geben Sie Telefon, E-Mail oder Namen an. Der Administrator prüft Ihr Profil und sendet Login-Daten direkt hierher.',
                    ru: 'Укажите ваш телефон, Email или ФИО. Администратор проверит профиль и пришлет логин или восстановит пароль прямо сюда.',
                  ),
                  style: TextStyle(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.85)
                        : const Color(0xFF334155),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Quick Action inquiry chips (wrapping cleanly without clipping)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildQuickChip(
                label: 'auth.recovery_chip_forgot_pw'.tr(),
                isDark: isDark,
                accentColor: accentColor,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _messageController.text = 'auth.recovery_chip_forgot_pw_text'.tr();
                },
              ),
              _buildQuickChip(
                label: 'auth.recovery_chip_forgot_login'.tr(),
                isDark: isDark,
                accentColor: accentColor,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _messageController.text = 'auth.recovery_chip_forgot_login_text'.tr();
                },
              ),
              _buildQuickChip(
                label: 'auth.recovery_chip_contacts'.tr(),
                isDark: isDark,
                accentColor: accentColor,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _messageController.text = 'auth.recovery_chip_contacts_text'.tr();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickChip({
    required String label,
    required bool isDark,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: isDark ? 0.08 : 0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.35),
            width: 1.1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: accentColor,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildMessagesStream(bool isDark, Color accentColor) {
    final messagesAsync = ref.watch(chatMessagesStreamProvider(_dialogId));

    return messagesAsync.when(
      data: (messages) {
        if (messages.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentColor.withValues(alpha: isDark ? 0.08 : 0.12),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Icon(
                      LucideIcons.messageSquareQuote,
                      color: accentColor,
                      size: 36,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'auth.recovery_no_messages'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'auth.recovery_no_messages_desc'.tr(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.5)
                          : const Color(0xFF475569),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // Auto-scroll on new messages
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(
              _scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        });

        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          physics: const BouncingScrollPhysics(),
          itemCount: messages.length,
          itemBuilder: (context, index) {
            final msg = messages[index];
            final bool isMe = msg.senderId != 'admin';
            final timeString =
                '${msg.timestamp.hour.toString().padLeft(2, '0')}:${msg.timestamp.minute.toString().padLeft(2, '0')}';
            final showDateDivider = index == 0 || !ChatDateDivider.isSameDay(messages[index - 1].timestamp, msg.timestamp);
            final bubble = _buildMessageBubble(msg, isMe, timeString, index, isDark, accentColor);

            if (showDateDivider) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ChatDateDivider(date: msg.timestamp, isDark: isDark),
                  bubble,
                ],
              );
            }
            return bubble;
          },
        );
      },
      loading: () => Center(
        child: CircularProgressIndicator(color: accentColor),
      ),
      error: (err, stack) => _buildChatErrorState(isDark, accentColor),
    );
  }

  Widget _buildChatErrorState(bool isDark, Color accentColor) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0A223D).withValues(alpha: 0.78)
                : Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
                  : const Color(0xFFBAE6FD),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFFB300).withValues(alpha: 0.12),
                  border: Border.all(
                    color: const Color(0xFFFFB300).withValues(alpha: 0.35),
                  ),
                ),
                child: const Icon(
                  LucideIcons.wifiOff,
                  color: Color(0xFFFFB300),
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _t(
                  'auth.recovery_chat_connect_title',
                  uk: 'Не вдалося підключитися до чату',
                  en: 'Could not connect to support chat',
                  de: 'Verbindung zum Support-Chat fehlgeschlagen',
                  ru: 'Не удалось подключиться к чату',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _t(
                  'auth.recovery_chat_connect_desc',
                  uk: 'Перевірте інтернет-зʼєднання та спробуйте ще раз. Якщо проблема повториться — напишіть на info@cityswim.ua.',
                  en: 'Please check your internet connection and try again, or contact info@cityswim.ua.',
                  de: 'Bitte prüfen Sie Ihre Internetverbindung und versuchen Sie es erneut oder schreiben Sie an info@cityswim.ua.',
                  ru: 'Проверьте подключение к интернету и попробуйте снова или напишите на info@cityswim.ua.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.68)
                      : const Color(0xFF475569),
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF0EA5E9) : const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  if (_dialogId.isNotEmpty) {
                    ref.invalidate(chatMessagesStreamProvider(_dialogId));
                  }
                  _initDialogId();
                },
                icon: const Icon(LucideIcons.refreshCw, size: 16),
                label: Text(
                  _t(
                    'common.retry',
                    uk: 'Спробувати знову',
                    en: 'Try again',
                    de: 'Erneut versuchen',
                    ru: 'Повторить',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    ChatMessage msg,
    bool isMe,
    String time,
    int index,
    bool isDark,
    Color accentColor,
  ) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isMe
                ? [
                    const Color(0xFF00C6FF),
                    const Color(0xFF0072FF),
                  ]
                : (isDark
                    ? [
                        const Color(0xFF102742).withValues(alpha: 0.95),
                        const Color(0xFF091728).withValues(alpha: 0.95),
                      ]
                    : const [
                        Colors.white,
                        Color(0xFFF8FAFC),
                      ]),
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(isMe ? 20 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 20),
          ),
          boxShadow: [
            BoxShadow(
              color: isMe
                  ? const Color(0xFF00C6FF).withValues(alpha: 0.25)
                  : Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(
            color: isMe
                ? const Color(0xFF38BDF8).withValues(alpha: 0.6)
                : (isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                    : const Color(0xFFBAE6FD)),
            width: 1.1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment:
                isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!isMe)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.shield,
                      color: accentColor,
                      size: 13,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'auth.admin_role_label'.tr(),
                      style: TextStyle(
                        color: accentColor.withValues(alpha: 0.9),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              if (!isMe) const SizedBox(height: 4),
              SelectableText(
                msg.text,
                style: TextStyle(
                  color: isMe || isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isMe)
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: msg.text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              _t(
                                'auth.copied_to_clipboard',
                                uk: 'Скопійовано в буфер обміну',
                                en: 'Copied to clipboard',
                                de: 'In die Zwischenablage kopiert',
                                ru: 'Скопировано в буфер обмена',
                              ),
                            ),
                            duration: const Duration(seconds: 2),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: const Color(0xFF10B981),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.copy,
                              size: 12,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.6)
                                  : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'common.copy'.tr(),
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.6)
                                    : const Color(0xFF64748B),
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Text(
                    time,
                    style: TextStyle(
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.75)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.45)
                              : const Color(0xFF64748B)),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ).animate().fadeIn(duration: 200.ms).slideY(begin: 0.08),
    );
  }

  Widget _buildInputArea(bool isDark, Color accentColor) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF071424).withValues(alpha: 0.95)
            : Colors.white.withValues(alpha: 0.94),
        border: Border(
          top: BorderSide(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                : const Color(0xFFBAE6FD),
            width: 1,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0B1E33).withValues(alpha: 0.8)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.3)
                      : const Color(0xFFCBD5E1),
                ),
              ),
              child: TextField(
                controller: _messageController,
                maxLines: 4,
                minLines: 1,
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 14.5,
                ),
                decoration: InputDecoration(
                  hintText: _t(
                    'auth.type_message_hint',
                    uk: 'Повідомлення адміністратору...',
                    en: 'Message to administrator...',
                    de: 'Nachricht an Administrator...',
                    ru: 'Сообщение администратору...',
                  ),
                  hintStyle: TextStyle(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.35)
                        : const Color(0xFF94A3B8),
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFF38BDF8), Color(0xFF0072FF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: IconButton(
              icon: _isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      LucideIcons.sendHorizontal,
                      color: Colors.white,
                      size: 20,
                    ),
              onPressed: _isSending ? null : () => _sendMessage(),
            ),
          ),
        ],
      ),
    );
  }
}
