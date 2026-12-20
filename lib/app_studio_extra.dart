part of 'app_studio.dart';

// ============================================================
//  تبويبات الاستوديو: الإشعارات، الملف الشخصي، الرسائل، الحركة.
//  المعاينات هنا تستعمل نفس عناصر الشاشات الحقيقية.
// ============================================================

Widget _h(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold)),
    );

Widget _note(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(t, style: const TextStyle(fontSize: 12)),
    );

class _Sw extends StatelessWidget {
  const _Sw(this.c, this.k, this.label);
  final AppCfg c;
  final String k, label;
  @override
  Widget build(BuildContext context) => SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: c.flag(k),
        onChanged: (v) => AppStudio.update((x) => x.ui[k] = v),
      );
}

class _Pick extends StatelessWidget {
  const _Pick(this.c, this.k, this.label, this.options);
  final AppCfg c;
  final String k, label;
  final Map<String, String> options;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final e in options.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: c.str(k) == e.key,
                onSelected: (_) => AppStudio.update((x) => x.ui[k] = e.key),
              ),
          ]),
          const SizedBox(height: 8),
        ],
      );
}

class _TextSetting extends StatelessWidget {
  const _TextSetting(this.c, this.k, this.label);
  final AppCfg c;
  final String k, label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: ValueKey('txt_$k'),
          initialValue: c.str(k),
          decoration: InputDecoration(labelText: label),
          onChanged: (s) => AppStudio.update((x) => x.ui[k] = s),
        ),
      );
}

/// اختيار صوت (مع تجربته فوراً).
class _SoundPick extends StatelessWidget {
  const _SoundPick(this.c, this.k, this.label, this.volKey,
      {this.allowDefault = false});
  final AppCfg c;
  final String k, label, volKey;
  final bool allowDefault;
  @override
  Widget build(BuildContext context) {
    final items = <String, String>{
      if (allowDefault) 'default': 'الافتراضي',
      ...AppSounds.labels,
    };
    final cur = items.containsKey(c.str(k)) ? c.str(k) : items.keys.first;
    return Row(children: [
      Expanded(child: Text(label)),
      DropdownButton<String>(
        value: cur,
        items: [
          for (final e in items.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) {
          if (v == null) return;
          AppStudio.update((x) => x.ui[k] = v);
          final play = v == 'default' ? c.str('nfSound') : v;
          AppSounds.play(play, volume: c.dbl(volKey));
        },
      ),
    ]);
  }
}

/// لون مخصّص لوضع معيّن؛ الفارغ = تلقائي.
class _ModeColor extends StatefulWidget {
  const _ModeColor(this.c, this.k, this.label, {required this.dark});
  final AppCfg c;
  final String k, label;
  final bool dark;
  @override
  State<_ModeColor> createState() => _ModeColorState();
}

class _ModeColorState extends State<_ModeColor> {
  static const _palette = [
    '#FFFFFF', '#000000', '#647F78', '#A4B8B0', '#6A3DF0', '#FF4F8B',
    '#1565C0', '#00897B', '#EF6C00', '#C62828', '#202936', '#F1F4F6',
  ];
  String get _key => widget.dark ? '${widget.k}Dark' : widget.k;
  String _val() => '${widget.c.ui[_key] ?? kUiDefaults[_key] ?? ''}';
  late final TextEditingController _t = TextEditingController(text: _val());

  @override
  void didUpdateWidget(_ModeColor old) {
    super.didUpdateWidget(old);
    final v = _val();
    if (_t.text.trim().toLowerCase() != v.toLowerCase()) _t.text = v;
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _set(String v) => AppStudio.update((x) => x.ui[_key] = v);

  @override
  Widget build(BuildContext context) {
    final v = _val();
    final isSet = widget.c.hasModeColor(widget.k, widget.dark);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(widget.label)),
          SizedBox(
            width: 110,
            child: TextField(
              controller: _t,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                  hintText: 'تلقائي', isDense: true, counterText: ''),
              maxLength: 7,
              onChanged: (s) {
                final h = s.trim().startsWith('#') ? s.trim() : '#${s.trim()}';
                if (s.trim().isEmpty) {
                  _set('');
                } else if (RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(h)) {
                  _set(h.toUpperCase());
                }
              },
            ),
          ),
          IconButton(
            tooltip: 'تلقائي',
            icon: const Icon(Icons.auto_awesome_outlined, size: 20),
            onPressed: isSet ? () => _set('') : null,
          ),
        ]),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final h in _palette)
            GestureDetector(
              onTap: () => _set(h),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Color(0xFF000000 | int.parse(h.substring(1), radix: 16)),
                  shape: BoxShape.circle,
                  border: Border.all(
                      width: 3,
                      color: v.toLowerCase() == h.toLowerCase()
                          ? Colors.blueAccent
                          : Colors.black26),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _DarkSwitch extends StatelessWidget {
  const _DarkSwitch(this.dark, this.onChanged);
  final bool dark;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                  value: false,
                  label: Text('الوضع الفاتح'),
                  icon: Icon(Icons.light_mode_outlined)),
              ButtonSegment(
                  value: true,
                  label: Text('الوضع الداكن'),
                  icon: Icon(Icons.dark_mode_outlined)),
            ],
            selected: {dark},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
          const SizedBox(height: 4),
          const Text('المعاينة تعرض الوضع الذي تعدّله.',
              style: TextStyle(fontSize: 12)),
        ],
      );
}

/// إطار معاينة بثيم الوضع المختار (فاتح/داكن) بغضّ النظر عن وضع التطبيق.
class _ThemedPreview extends StatelessWidget {
  const _ThemedPreview({required this.dark, required this.child});
  final bool dark;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final t = dark ? AppTheme.dark() : AppTheme.light();
    return Theme(
      data: t,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black26),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(color: t.scaffoldBackgroundColor, child: child),
      ),
    );
  }
}

Widget _resetBtn(List<String> prefixes, String label) => OutlinedButton.icon(
      icon: const Icon(Icons.restore),
      label: Text(label),
      onPressed: () => AppStudio.update(
          (x) => x.ui.removeWhere((k, _) => prefixes.any(k.startsWith))),
    );

const _demoUser = AppUser(
  id: 'demo',
  name: 'سارة أحمد',
  handle: 'sara',
  colorValue: 0xFF647F78,
  bio: 'أحب القراءة والتصوير وصناعة القهوة',
);

// ------------------------- الإشعارات -------------------------

class _NotifTab extends StatefulWidget {
  const _NotifTab(this.c);
  final AppCfg c;
  @override
  State<_NotifTab> createState() => _NotifTabState();
}

class _NotifTabState extends State<_NotifTab> {
  bool _dark = ThemeController.mode.value == ThemeMode.dark;
  NotificationType _type = NotificationType.like;

  static const _typeLabels = {
    NotificationType.like: 'الإعجاب',
    NotificationType.comment: 'التعليق',
    NotificationType.reply: 'الرد',
    NotificationType.follow: 'المتابعة',
    NotificationType.mention: 'الذكر',
    NotificationType.friendRequest: 'طلب صداقة',
    NotificationType.friendAccept: 'قبول صداقة',
    NotificationType.storyReaction: 'تفاعل مع القصة',
    NotificationType.bawhMatch: 'تطابق بوح',
  };

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final text = notificationSentence(_type, 'سارة', female: true);
    return ListView(padding: const EdgeInsets.all(14), children: [
      _DarkSwitch(_dark, (v) => setState(() => _dark = v)),
      const SizedBox(height: 8),
      _ThemedPreview(
        dark: _dark,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Center(
            child: NotificationBannerCard(text: text, cfg: c, type: _type),
          ),
        ),
      ),
      Wrap(spacing: 8, children: [
        for (final e in _typeLabels.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: _type == e.key,
            onSelected: (_) => setState(() => _type = e.key),
          ),
      ]),
      const SizedBox(height: 8),
      FilledButton.icon(
        icon: const Icon(Icons.notifications_active_outlined),
        label: const Text('جرّب الإشعار الآن (لافتة + صوت)'),
        onPressed: () => LiveNotifications.show(text, type: _type),
      ),
      _h('عام'),
      _Sw(c, 'nfEnabled', 'إظهار لافتة الإشعار'),
      _Sw(c, 'nfHaptic', 'اهتزاز خفيف عند الوصول'),
      _h('الأصوات'),
      _Sw(c, 'nfSoundOn', 'تشغيل أصوات الإشعارات'),
      _UiSlider(c, 'nfVolume', 'مستوى الصوت', 0, 1,
          divisions: 20, decimals: 2),
      _SoundPick(c, 'nfSound', 'الصوت الافتراضي', 'nfVolume'),
      _note('صوت خاص لكل نوع إشعار (الافتراضي = الصوت أعلاه):'),
      for (final e in _typeLabels.entries)
        _SoundPick(c, 'nfSound_${e.key.name}', e.value, 'nfVolume',
            allowDefault: true),
      _h('مكان الظهور والحركة'),
      _Pick(c, 'nfPosition', 'المكان',
          const {'top': 'أعلى', 'center': 'الوسط', 'bottom': 'أسفل'}),
      _UiSlider(c, 'nfOffset', 'المسافة عن الحافة', 0, 160,
          divisions: 32, unit: ' px'),
      _Pick(c, 'nfAnim', 'الحركة',
          const {'drop': 'قطرة', 'slide': 'انزلاق', 'fade': 'ظهور'}),
      _UiSlider(c, 'nfDuration', 'مدة البقاء (ثوانٍ)', 2, 10,
          divisions: 16, decimals: 1),
      _Sw(c, 'nfTapDismiss', 'الضغط على اللافتة يغلقها'),
      _h('الألوان'),
      _Pick(c, 'nfColorMode', 'لون اللافتة', const {
        'theme': 'لون الوضع',
        'surface': 'لون السطح',
        'custom': 'مخصّص'
      }),
      if (c.str('nfColorMode') == 'custom') ...[
        _ModeColor(c, 'nfBg', 'لون الخلفية', dark: _dark),
        _ModeColor(c, 'nfText', 'لون الكتابة', dark: _dark),
      ],
      _ModeColor(c, 'nfIconColor', 'لون الأيقونة (تلقائي = لون الكتابة)',
          dark: _dark),
      _h('الشكل'),
      Wrap(spacing: 8, children: [
        ChoiceChip(
          label: const Text('خط التطبيق'),
          selected: c.str('nfFont').isEmpty,
          onSelected: (_) => AppStudio.update((x) => x.ui['nfFont'] = ''),
        ),
        for (final f in AppFonts.library)
          ChoiceChip(
            label: Text(f.label),
            selected: c.str('nfFont') == f.key,
            onSelected: (_) => AppStudio.update((x) => x.ui['nfFont'] = f.key),
          ),
      ]),
      _UiSlider(c, 'nfTextSize', 'حجم الخط', 11, 24, divisions: 13),
      _Sw(c, 'nfBold', 'خط عريض'),
      _Sw(c, 'nfShowIcon', 'إظهار الأيقونة'),
      _Sw(c, 'nfIconByType', 'أيقونة بحسب نوع الإشعار (بدل الجرس)'),
      _UiSlider(c, 'nfIconSize', 'حجم الأيقونة', 14, 40, divisions: 26),
      _UiSlider(c, 'nfMinHeight', 'الارتفاع', 40, 140, divisions: 25),
      _UiSlider(c, 'nfMaxWidth', 'أقصى عرض', 240, 520, divisions: 28),
      _UiSlider(c, 'nfRadius', 'استدارة الحواف', 0, 44, divisions: 22),
      _UiSlider(c, 'nfMaxLines', 'أقصى عدد أسطر', 1, 4, divisions: 3),
      _Sw(c, 'nfBorder', 'إطار'),
      _Sw(c, 'nfShadow', 'ظل'),
      _h('شاشة الإشعارات (القائمة)'),
      _UiSlider(c, 'nlAvatarRadius', 'حجم الصورة', 16, 36, divisions: 20),
      _Sw(c, 'nlShowBadge', 'أيقونة نوع الإشعار فوق الصورة'),
      _UiSlider(c, 'nlBadgeSize', 'حجم أيقونة النوع', 8, 20, divisions: 12),
      _UiSlider(c, 'nlTitleSize', 'حجم الجملة', 11, 20, divisions: 9),
      _UiSlider(c, 'nlSubSize', 'حجم النص الفرعي', 10, 18, divisions: 8),
      _Sw(c, 'nlShowPreview', 'معاينة نص التعليق'),
      _Sw(c, 'nlShowTime', 'وقت الإشعار'),
      _UiSlider(c, 'nlUnreadTint', 'تمييز غير المقروء', 0, 60, divisions: 30),
      _UiSlider(c, 'nlRowPadV', 'الحشو العمودي', 0, 16, divisions: 16),
      _UiSlider(c, 'nlRowPadH', 'الحشو الجانبي', 8, 32, divisions: 24),
      _Sw(c, 'nlDivider', 'خط فاصل بين الإشعارات'),
      _Sw(c, 'nlLongPressDelete', 'حذف الإشعار بالضغط المطوّل'),
      _Sw(c, 'nlMenuBtn', 'زر الخيارات أعلى الإشعارات'),
      _Sw(c, 'cmOwnerDelete', 'صاحب المنشور يحذف تعليقات الآخرين'),
      const SizedBox(height: 12),
      _resetBtn(const ['nf', 'nl', 'cm'], 'إعادة ضبط الإشعارات'),
    ]);
  }
}

// ------------------------- الملف الشخصي -------------------------

class _ProfileSettingsTab extends StatefulWidget {
  const _ProfileSettingsTab(this.c);
  final AppCfg c;
  @override
  State<_ProfileSettingsTab> createState() => _ProfileSettingsTabState();
}

class _ProfileSettingsTabState extends State<_ProfileSettingsTab> {
  bool _dark = ThemeController.mode.value == ThemeMode.dark;
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return ListView(padding: const EdgeInsets.all(14), children: [
      _DarkSwitch(_dark, (v) => setState(() => _dark = v)),
      const SizedBox(height: 8),
      _note('كل ما هنا يطبَّق على ملفي وملف الآخرين معاً.'),
      _ThemedPreview(
        dark: _dark,
        child: Column(children: [
          IgnorePointer(
            child: Column(children: [
              const ProfileHeaderStack(
                user: _demoUser,
                endButtons: [
                  ProfileRoundButton(icon: Icons.edit_outlined, onTap: _noop),
                  ProfileRoundButton(
                      icon: Icons.more_horiz_rounded, onTap: _noop),
                ],
              ),
              SizedBox(height: ProfileHeaderStack.gapBelow(c)),
              const ProfileIdentity(
                  name: 'سارة أحمد',
                  handle: 'sara',
                  following: 128,
                  followers: 2400,
                  friends: 57),
              ProfileInfoCard(
                bio: _demoUser.bio,
                chips: buildProfileChips(
                    location: 'الرياض، السعودية',
                    birth: DateTime(1998, 5, 12),
                    joined: DateTime(2024, 3, 1)),
              ),
              SizedBox(height: c.dbl('pfGapAfterHeader')),
            ]),
          ),
          ProfileTabsBar(
              index: effectiveProfileTab(_tab),
              onChanged: (i) => setState(() => _tab = i)),
          _MiniGrid(c),
          const SizedBox(height: 12),
        ]),
      ),
      _h('الغلاف'),
      _UiSlider(c, 'pfCoverHeight', 'ارتفاع الغلاف', 80, 240, divisions: 32),
      _UiSlider(c, 'pfCoverRadius', 'استدارة الغلاف', 0, 44, divisions: 22),
      _UiSlider(c, 'pfCoverMarginH', 'الهامش الجانبي', 0, 32, divisions: 16),
      _h('الصورة الشخصية'),
      _UiSlider(c, 'pfAvatarRadius', 'حجم الصورة', 28, 70, divisions: 42),
      _UiSlider(c, 'pfAvatarRing', 'سماكة الحلقة', 0, 10, divisions: 10),
      _h('الأزرار فوق الغلاف'),
      _Pick(c, 'pfBtnStyle', 'لون الأزرار', const {
        'dark': 'داكن شفاف',
        'theme': 'لون الوضع',
        'light': 'فاتح'
      }),
      _UiSlider(c, 'pfBtnSize', 'حجم الزر', 30, 56, divisions: 26),
      _UiSlider(c, 'pfBtnIconSize', 'حجم الأيقونة', 14, 30, divisions: 16),
      _Sw(c, 'pfBtnEdit', 'زر التعديل'),
      _Sw(c, 'pfBtnShare', 'زر المشاركة (مع تفعيل اليوزر)'),
      _note('زر «المزيد» ثابت لأن منه الوصول إلى الاستوديو.'),
      _h('الاسم والأعداد'),
      _UiSlider(c, 'pfNameSize', 'حجم الاسم', 16, 36, divisions: 20),
      _Sw(c, 'pfShowHandle', 'إظهار اليوزر (مع تفعيله في features.dart)'),
      _Sw(c, 'pfShowCounts', 'إظهار الأعداد'),
      _Sw(c, 'pfShowFollowing', 'عدد المتابَعين'),
      _Sw(c, 'pfShowFollowers', 'عدد المتابِعين'),
      _Sw(c, 'pfShowFriends', 'عدد الأصدقاء'),
      _UiSlider(c, 'pfCountSize', 'حجم الأعداد', 12, 24, divisions: 12),
      _UiSlider(c, 'pfCountGap', 'المسافة بين الأعداد', 6, 40, divisions: 34),
      _h('النبذة والمعلومات'),
      _Sw(c, 'pfShowBio', 'النبذة'),
      _UiSlider(c, 'pfBioSize', 'حجم النبذة', 12, 24, divisions: 12),
      _Sw(c, 'pfShowChips', 'شرائح المعلومات'),
      _Sw(c, 'pfShowBirth', 'الميلاد'),
      _Sw(c, 'pfShowJoined', 'تاريخ الانضمام'),
      _Sw(c, 'pfShowLocation', 'الموقع'),
      _UiSlider(c, 'pfChipSize', 'حجم الشرائح', 10, 20, divisions: 10),
      _h('التبويبات (الحبّة المطاطية)'),
      _Sw(c, 'pfShowTabs', 'إظهار شريط التبويبات'),
      _Sw(c, 'pfTabImages', 'تبويب الصور'),
      _UiSlider(c, 'pfTabsHeight', 'ارتفاع الشريط', 34, 60, divisions: 26),
      _Sw(c, 'pfTabsTrack', 'خلفية الشريط خلف الحبّة'),
      _h('شبكة الصور'),
      _UiSlider(c, 'pfGridGap', 'المسافة بين الصور', 0, 16, divisions: 16),
      _UiSlider(c, 'pfGridRadius', 'استدارة الصور', 0, 28, divisions: 14),
      _h('ملف الآخرين'),
      _UiSlider(c, 'pfActionHeight', 'ارتفاع الأزرار', 34, 60, divisions: 26),
      _Sw(c, 'pfShowFriendBtn', 'زر الصداقة'),
      _Sw(c, 'pfShowMsgBtn', 'زر الرسائل'),
      _UiSlider(c, 'pfGapAfterHeader', 'المسافة قبل التبويبات', 0, 40,
          divisions: 20),
      _note('نص زر المتابعة وشكله ومدة حركته: تبويب «الحركة».'),
      const SizedBox(height: 12),
      _resetBtn(const ['pf'], 'إعادة ضبط الملف الشخصي'),
    ]);
  }
}

void _noop() {}

class _MiniGrid extends StatelessWidget {
  const _MiniGrid(this.c);
  final AppCfg c;
  @override
  Widget build(BuildContext context) {
    final g = c.dbl('pfGridGap');
    final r = c.dbl('pfGridRadius');
    Widget box(double s, int a) => Container(
          width: s,
          height: s,
          decoration: BoxDecoration(
            color: context.colors.primary.withAlpha(a),
            borderRadius: BorderRadius.circular(r),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(children: [
        box(110, 90),
        SizedBox(width: g),
        Column(children: [box(52, 60), SizedBox(height: g), box(52, 40)]),
      ]),
    );
  }
}

// ------------------------- الرسائل -------------------------

class _MessagesTab extends StatefulWidget {
  const _MessagesTab(this.c);
  final AppCfg c;
  @override
  State<_MessagesTab> createState() => _MessagesTabState();
}

class _MessagesTabState extends State<_MessagesTab> {
  bool _dark = ThemeController.mode.value == ThemeMode.dark;
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final convs = [
      Conversation(
          id: '1', user: _demoUser, lastMessage: 'مرحباً! كيف حالك؟', time: 'الآن', unread: 2),
      Conversation(
          id: '2',
          user: const AppUser(
              id: 'd2', name: 'خالد', handle: 'k', colorValue: 0xFF4C6FFF),
          lastMessage: 'تمام، نلتقي غداً',
          time: 'قبل ٣ س'),
    ];
    return ListView(padding: const EdgeInsets.all(14), children: [
      _DarkSwitch(_dark, (v) => setState(() => _dark = v)),
      const SizedBox(height: 8),
      _ThemedPreview(
        dark: _dark,
        child: IgnorePointer(
          child: Column(children: [
            for (final cv in convs)
              ConversationTileView(conversation: cv, openProfile: false),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: c.dbl('chListPad')),
              child: Column(children: [
                ChatBubble(
                    mine: false,
                    text: 'مرحباً! كيف حالك؟',
                    time: DateTime(2026, 1, 1, 9, 30)),
                ChatBubble(
                    mine: true,
                    text: 'بخير الحمد لله، وأنت؟',
                    time: DateTime(2026, 1, 1, 9, 31)),
                if (c.flag('chShowTyping'))
                  const Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TypingDrops()),
              ]),
            ),
            ChatInputBar(controller: _ctrl, onSend: _noop),
          ]),
        ),
      ),
      FilledButton.icon(
        icon: const Icon(Icons.volume_up_outlined),
        label: const Text('جرّب صوت رسالة واردة'),
        onPressed: () =>
            AppSounds.play(c.str('msgInSound'), volume: c.dbl('msgVolume')),
      ),
      _h('قائمة الرسائل'),
      _Sw(c, 'msShowNewBtn', 'زر محادثة جديدة'),
      _Pick(c, 'msNewIcon', 'أيقونة الزر',
          const {'edit': 'قلم', 'add': 'إضافة', 'chat': 'محادثة'}),
      _UiSlider(c, 'msAvatarRadius', 'حجم الصورة', 18, 38, divisions: 20),
      _UiSlider(c, 'msNameSize', 'حجم الاسم', 12, 22, divisions: 10),
      _Sw(c, 'msShowPreview', 'معاينة آخر رسالة'),
      _UiSlider(c, 'msPreviewSize', 'حجم المعاينة', 10, 20, divisions: 10),
      _Sw(c, 'msShowTime', 'وقت آخر رسالة'),
      _UiSlider(c, 'msTimeSize', 'حجم الوقت', 8, 16, divisions: 8),
      _Sw(c, 'msDivider', 'خط فاصل'),
      _UiSlider(c, 'msRowPadV', 'الحشو العمودي', 0, 16, divisions: 16),
      _UiSlider(c, 'msRowPadH', 'الحشو الجانبي', 8, 32, divisions: 24),
      _Sw(c, 'msUnreadBold', 'خط عريض لغير المقروء'),
      _UiSlider(c, 'msUnreadTint', 'تمييز غير المقروء', 0, 60, divisions: 30),
      _UiSlider(c, 'msBadgeSize', 'حجم رقم العدّاد', 9, 16, divisions: 7),
      _ModeColor(c, 'msBadgeColor', 'لون العدّاد', dark: _dark),
      _TextSetting(c, 'msEmptyText', 'نص القائمة الفارغة'),
      _h('فقاعات المحادثة'),
      _UiSlider(c, 'chBubbleRadius', 'استدارة الفقاعة', 4, 32, divisions: 28),
      _UiSlider(c, 'chPadH', 'الحشو الجانبي', 6, 28, divisions: 22),
      _UiSlider(c, 'chPadV', 'الحشو العمودي', 4, 22, divisions: 18),
      _UiSlider(c, 'chMaxWidth', 'أقصى عرض (نسبة)', 0.5, 0.95,
          divisions: 18, decimals: 2),
      _UiSlider(c, 'chTextSize', 'حجم الخط', 12, 22, divisions: 10),
      _UiSlider(c, 'chLineHeight', 'ارتفاع السطر', 1.1, 2.0,
          divisions: 18, decimals: 1),
      _UiSlider(c, 'chBubbleGap', 'المسافة بين الفقاعات', 0, 16, divisions: 16),
      _UiSlider(c, 'chListPad', 'هامش المحادثة', 4, 32, divisions: 28),
      _Sw(c, 'chShowTime', 'الوقت تحت كل رسالة'),
      _UiSlider(c, 'chTimeSize', 'حجم وقت الرسالة', 8, 14, divisions: 6),
      _h('صور الدردشة'),
      _UiSlider(c, 'chImgRadius', 'استدارة حواف الصورة', 0, 32, divisions: 32),
      _UiSlider(c, 'chImgPad', 'الحشو حول الصورة', 0, 12, divisions: 12),
      _UiSlider(c, 'chImgMaxW', 'أقصى عرض', 120, 320, divisions: 20),
      _UiSlider(c, 'chImgMaxH', 'أقصى ارتفاع', 120, 480, divisions: 36),
      _UiSlider(c, 'chImgMinW', 'أدنى عرض (0 = بلا)', 0, 240, divisions: 24),
      _Sw(c, 'chImgFixedSize', 'قياس ثابت لكل الصور'),
      _Sw(c, 'chImgContain', 'عرض الصورة كاملة بلا قص'),
      _UiSlider(c, 'chImgBorder', 'سماكة الإطار', 0, 4, divisions: 8, decimals: 1),
      _UiSlider(c, 'chImgLoadSize', 'حجم مكان التحميل', 80, 240, divisions: 16),
      _UiSlider(c, 'chImgStripH', 'ارتفاع شريط الوقت أسفل الصورة', 14, 36, divisions: 22),
      _h('ألوان المحادثة'),
      _ModeColor(c, 'chMineBg', 'فقاعتي: الخلفية', dark: _dark),
      _ModeColor(c, 'chMineText', 'فقاعتي: الكتابة', dark: _dark),
      _ModeColor(c, 'chOtherBg', 'فقاعة الطرف الآخر: الخلفية', dark: _dark),
      _ModeColor(c, 'chOtherText', 'فقاعة الطرف الآخر: الكتابة', dark: _dark),
      _ModeColor(c, 'chBg', 'خلفية المحادثة', dark: _dark),
      _ModeColor(c, 'chTypingColor', 'لون «يكتب الآن»', dark: _dark),
      _h('الشريط العلوي وشريط الكتابة'),
      _Sw(c, 'chShowAppBarAvatar', 'صورة الطرف الآخر في الأعلى'),
      _UiSlider(c, 'chAppBarAvatar', 'حجم الصورة', 10, 24, divisions: 14),
      _Sw(c, 'chShowTyping', 'مؤشر «يكتب الآن»'),
      _UiSlider(c, 'chInputRadius', 'استدارة حقل الكتابة', 0, 32, divisions: 16),
      _UiSlider(c, 'chSendIconSize', 'حجم زر الإرسال', 16, 34, divisions: 18),
      _ModeColor(c, 'chSendIconColor', 'لون زر الإرسال', dark: _dark),
      _ModeColor(c, 'chInputBg', 'خلفية حقل الكتابة', dark: _dark),
      _UiSlider(c, 'chMaxLength', 'أقصى طول للرسالة', 200, 4000,
          divisions: 38),
      _TextSetting(c, 'chInputHint', 'نص الحقل'),
      _TextSetting(c, 'chEmptyText', 'نص المحادثة الفارغة'),
      _h('أصوات الرسائل'),
      _Sw(c, 'msgSoundOn', 'تشغيل أصوات الرسائل'),
      _UiSlider(c, 'msgVolume', 'مستوى الصوت', 0, 1,
          divisions: 20, decimals: 2),
      _SoundPick(c, 'msgInSound', 'صوت الرسالة الواردة', 'msgVolume'),
      _SoundPick(c, 'msgSendSound', 'صوت الإرسال', 'msgVolume'),
      const SizedBox(height: 12),
      _resetBtn(const ['ms', 'ch'], 'إعادة ضبط الرسائل'),
    ]);
  }
}

// ------------------------- الحركة -------------------------

class _MotionTab extends StatefulWidget {
  const _MotionTab(this.c);
  final AppCfg c;
  @override
  State<_MotionTab> createState() => _MotionTabState();
}

class _MotionTabState extends State<_MotionTab> {
  bool _following = false;
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return ListView(padding: const EdgeInsets.all(14), children: [
      _h('جرّب الحركة'),
      _note('اضغط زر المتابعة وبدّل التبويبات لترى أثر التعديل مباشرة.'),
      Row(children: [
        DropFollowButton(
            following: _following,
            onTap: () => setState(() => _following = !_following),
            width: 130,
            height: 42),
        const SizedBox(width: 16),
        DropFollowButton(
            following: _following,
            onTap: () => setState(() => _following = !_following),
            width: 64,
            height: 26),
      ]),
      const SizedBox(height: 16),
      ElasticTabsBar(
        index: _tab,
        onChanged: (i) => setState(() => _tab = i),
        height: 44,
        labels: const [Text('الرئيسية'), Text('استكشاف'), Text('الرسائل')],
      ),
      _h('الحبّة المطاطية (التنقل + الملف + المتفاعلون)'),
      _UiSlider(c, 'moElastic', 'قوة المطاطية', 0.4, 2.2,
          divisions: 18, decimals: 1),
      _UiSlider(c, 'moNavMs', 'مدة حبّة التنقل (ms)', 300, 1200,
          divisions: 18),
      _UiSlider(c, 'moNavPillW', 'عرض حبّة التنقل', 40, 120, divisions: 16),
      _UiSlider(c, 'moNavPillH', 'ارتفاع حبّة التنقل', 22, 48, divisions: 26),
      _UiSlider(c, 'moTabMs', 'مدة حبّة التبويبات (ms)', 300, 1200,
          divisions: 18),
      _h('زر المتابعة'),
      _TextSetting(c, 'followText', 'نص «متابعة»'),
      _TextSetting(c, 'followingText', 'نص «أتابع»'),
      _Pick(c, 'followStyle', 'شكل حالة «أتابع»', const {
        'tonal': 'هادئ',
        'outline': 'إطار',
        'filled': 'ممتلئ'
      }),
      _UiSlider(c, 'moFollowMs', 'مدة الحركة (ms)', 400, 1600, divisions: 24),
      _h('الأشكال الموحّدة'),
      _note('تتبعها الأزرار والحقول والإشعارات المنبثقة والأوراق السفلية في كل الشاشات.'),
      _UiSlider(c, 'dsRadiusS', 'استدارة صغيرة', 4, 24, divisions: 20),
      _UiSlider(c, 'dsRadiusM', 'استدارة متوسطة', 6, 32, divisions: 26),
      _UiSlider(c, 'dsRadiusL', 'استدارة كبيرة (الأوراق السفلية)', 12, 44,
          divisions: 32),
      const SizedBox(height: 12),
      _resetBtn(const ['mo', 'follow', 'ds'], 'إعادة ضبط الحركة والأشكال'),
    ]);
  }
}
