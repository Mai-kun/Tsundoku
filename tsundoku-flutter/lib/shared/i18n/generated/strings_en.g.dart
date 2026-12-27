///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import
// dart format off

part of 'strings.g.dart';

// Path: <root>
typedef TranslationsEn = Translations; // ignore: unused_element
class Translations with BaseTranslations<AppLocale, Translations> {
	/// Returns the current translations of the given [context].
	///
	/// Usage:
	/// final t = Translations.of(context);
	static Translations of(BuildContext context) => InheritedLocaleData.of<AppLocale, Translations>(context).translations;

	/// You can call this constructor and build your own translation instance of this locale.
	/// Constructing via the enum [AppLocale.build] is preferred.
	Translations({Map<String, Node>? overrides, PluralResolver? cardinalResolver, PluralResolver? ordinalResolver, TranslationMetadata<AppLocale, Translations>? meta})
		: assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
		  _meta = meta ?? TranslationMetadata(
		    locale: AppLocale.en,
		    overrides: overrides ?? {},
		    cardinalResolver: cardinalResolver,
		    ordinalResolver: ordinalResolver,
		  ) {
		_meta.setFlatMapFunction(_flatMapFunction);
	}

	/// Metadata for the translations of <en>.
	final TranslationMetadata<AppLocale, Translations> _meta;
	@override TranslationMetadata<AppLocale, Translations> get $meta => _meta;

	/// Access flat map
	dynamic operator[](String key) => _meta.getTranslation(key);

	late final Translations _root = this; // ignore: unused_field

	Translations $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) => Translations(meta: meta ?? this.$meta);

	// Translations
	late final Translations$activity$en activity = Translations$activity$en.internal(_root);
	late final Translations$appearance$en appearance = Translations$appearance$en.internal(_root);
	late final Translations$arrowsFlow$en arrowsFlow = Translations$arrowsFlow$en.internal(_root);
	late final Translations$backgroundJobs$en backgroundJobs = Translations$backgroundJobs$en.internal(_root);
	late final Translations$calendarFlow$en calendarFlow = Translations$calendarFlow$en.internal(_root);
	late final Translations$card$en card = Translations$card$en.internal(_root);
	late final Translations$chronicleCycles$en chronicleCycles = Translations$chronicleCycles$en.internal(_root);
	late final Translations$closeAppModal$en closeAppModal = Translations$closeAppModal$en.internal(_root);
	late final Translations$common$en common = Translations$common$en.internal(_root);
	late final Translations$confirmDialog$en confirmDialog = Translations$confirmDialog$en.internal(_root);
	late final Translations$contextMenu$en contextMenu = Translations$contextMenu$en.internal(_root);
	late final Translations$controlsFlow$en controlsFlow = Translations$controlsFlow$en.internal(_root);
	late final Translations$coversModal$en coversModal = Translations$coversModal$en.internal(_root);
	late final Translations$createModal$en createModal = Translations$createModal$en.internal(_root);
	late final Translations$creator$en creator = Translations$creator$en.internal(_root);
	late final Translations$cycleStats$en cycleStats = Translations$cycleStats$en.internal(_root);
	late final Translations$cycles$en cycles = Translations$cycles$en.internal(_root);
	late final Translations$detail$en detail = Translations$detail$en.internal(_root);
	late final Translations$detailFlow$en detailFlow = Translations$detailFlow$en.internal(_root);
	late final Translations$detailModal$en detailModal = Translations$detailModal$en.internal(_root);
	late final Translations$detailedScore$en detailedScore = Translations$detailedScore$en.internal(_root);
	late final Translations$dropReason$en dropReason = Translations$dropReason$en.internal(_root);
	late final Translations$editWorkspace$en editWorkspace = Translations$editWorkspace$en.internal(_root);
	late final Translations$editorFlow$en editorFlow = Translations$editorFlow$en.internal(_root);
	late final Translations$episodes$en episodes = Translations$episodes$en.internal(_root);
	late final Translations$errors$en errors = Translations$errors$en.internal(_root);
	late final Translations$franchise$en franchise = Translations$franchise$en.internal(_root);
	late final Translations$franchiseDialog$en franchiseDialog = Translations$franchiseDialog$en.internal(_root);
	late final Translations$franchiseNavigation$en franchiseNavigation = Translations$franchiseNavigation$en.internal(_root);
	late final Translations$genres$en genres = Translations$genres$en.internal(_root);
	late final Translations$goalCycles$en goalCycles = Translations$goalCycles$en.internal(_root);
	late final Translations$goals$en goals = Translations$goals$en.internal(_root);
	late final Translations$goalsFlow$en goalsFlow = Translations$goalsFlow$en.internal(_root);
	late final Translations$gridFlow$en gridFlow = Translations$gridFlow$en.internal(_root);
	late final Translations$grouping$en grouping = Translations$grouping$en.internal(_root);
	late final Translations$header$en header = Translations$header$en.internal(_root);
	late final Translations$holdToDelete$en holdToDelete = Translations$holdToDelete$en.internal(_root);
	late final Translations$home$en home = Translations$home$en.internal(_root);
	late final Translations$iconFlow$en iconFlow = Translations$iconFlow$en.internal(_root);
	late final Translations$importModal$en importModal = Translations$importModal$en.internal(_root);
	late final Translations$importsFlow$en importsFlow = Translations$importsFlow$en.internal(_root);
	late final Translations$jobsFlow$en jobsFlow = Translations$jobsFlow$en.internal(_root);
	late final Translations$library$en library = Translations$library$en.internal(_root);
	late final Translations$mediaDetailUi$en mediaDetailUi = Translations$mediaDetailUi$en.internal(_root);
	late final Translations$navigation$en navigation = Translations$navigation$en.internal(_root);
	late final Translations$profileFlow$en profileFlow = Translations$profileFlow$en.internal(_root);
	late final Translations$progress$en progress = Translations$progress$en.internal(_root);
	late final Translations$recoFlow$en recoFlow = Translations$recoFlow$en.internal(_root);
	late final Translations$searchAliases$en searchAliases = Translations$searchAliases$en.internal(_root);
	late final Translations$searchFlow$en searchFlow = Translations$searchFlow$en.internal(_root);
	late final Translations$searchModal$en searchModal = Translations$searchModal$en.internal(_root);
	late final Translations$selectFlow$en selectFlow = Translations$selectFlow$en.internal(_root);
	late final Translations$serverConnect$en serverConnect = Translations$serverConnect$en.internal(_root);
	late final Translations$settings$en settings = Translations$settings$en.internal(_root);
	late final Translations$settingsModal$en settingsModal = Translations$settingsModal$en.internal(_root);
	late final Translations$shellFlow$en shellFlow = Translations$shellFlow$en.internal(_root);
	late final Translations$smartFlow$en smartFlow = Translations$smartFlow$en.internal(_root);
	late final Translations$sort$en sort = Translations$sort$en.internal(_root);
	late final Translations$staleTriage$en staleTriage = Translations$staleTriage$en.internal(_root);
	late final Translations$stats$en stats = Translations$stats$en.internal(_root);
	late final Translations$statsFlow$en statsFlow = Translations$statsFlow$en.internal(_root);
	late final Translations$status$en status = Translations$status$en.internal(_root);
	late final Translations$timeBudget$en timeBudget = Translations$timeBudget$en.internal(_root);
	late final Translations$toast$en toast = Translations$toast$en.internal(_root);
	late final Translations$types$en types = Translations$types$en.internal(_root);
	late final Translations$views$en views = Translations$views$en.internal(_root);
}

// Path: activity
class Translations$activity$en {
	Translations$activity$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Outcome unknown. Refresh your library.'
	String get unknownOutcome => 'Outcome unknown. Refresh your library.';

	/// en: 'Cancel task'
	String get cancel => 'Cancel task';

	/// Accessibility label for button cancelling sync of {title}
	///
	/// en: 'Cancel sync of "{title: String}"'
	String cancelAria({required String title}) => 'Cancel sync of "${title}"';

	/// en: 'Cancelled'
	String get cancelled => 'Cancelled';

	/// en: 'Done'
	String get completed => 'Done';

	/// en: 'Cover not found'
	String get coverMissing => 'Cover not found';

	/// en: 'No active tasks'
	String get empty => 'No active tasks';

	/// en: 'Add a title from search — its sync progress will show up here.'
	String get emptyHint => 'Add a title from search — its sync progress will show up here.';

	/// en: 'Failed'
	String get failed => 'Failed';

	/// en: 'Background processes'
	String get label => 'Background processes';

	/// en: 'Loading cover…'
	String get loadingCover => 'Loading cover…';

	/// en: 'Loading seasons…'
	String get loadingSeasons => 'Loading seasons…';

	/// en: 'Open background processes'
	String get open => 'Open background processes';

	/// en: 'Queued'
	String get queued => 'Queued';

	/// en: 'Refresh rate limits'
	String get rateLimitsRefresh => 'Refresh rate limits';

	/// en: 'API Rate Limits'
	String get rateLimitsTitle => 'API Rate Limits';

	/// en: 'Unlimited'
	String get rateLimitsUnlimited => 'Unlimited';

	/// API rate limit counter showing {remaining} requests left out of {limit}
	///
	/// en: 'Remaining: {remaining: num} / {limit: num}'
	String remaining({required num remaining, required num limit}) => 'Remaining: ${remaining} / ${limit}';

	/// Countdown label showing seconds until an API rate limit resets ({sec})
	///
	/// en: 'Reset in {sec: num}s'
	String resetInSeconds({required num sec}) => 'Reset in ${sec}s';

	/// en: 'Reset ready'
	String get resetReady => 'Reset ready';

	/// en: 'Syncing'
	String get syncing => 'Syncing';

	/// en: 'Task timed out'
	String get timedOut => 'Task timed out';

	/// en: 'The task exceeded its time limit'
	String get timeoutError => 'The task exceeded its time limit';
}

// Path: appearance
class Translations$appearance$en {
	Translations$appearance$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Show secret'
	String get showSecret => 'Show secret';

	/// en: 'Hide secret'
	String get hideSecret => 'Hide secret';

	/// en: 'Increase value'
	String get increaseValue => 'Increase value';

	/// en: 'Decrease value'
	String get decreaseValue => 'Decrease value';

	/// en: 'On this device'
	String get device => 'On this device';

	/// en: 'Preview · unsaved changes'
	String get preview => 'Preview · unsaved changes';

	/// en: 'Discard appearance changes?'
	String get discardTitle => 'Discard appearance changes?';

	/// en: 'Discard changes'
	String get discard => 'Discard changes';

	/// en: 'Keep editing'
	String get keepEditing => 'Keep editing';

	/// en: 'Reset appearance'
	String get resetVisual => 'Reset appearance';

	/// en: 'Apply'
	String get apply => 'Apply';

	/// en: 'Appearance saved'
	String get saved => 'Appearance saved';

	/// en: 'Appearance could not be saved. Try again or cancel to restore the previous settings.'
	String get failed => 'Appearance could not be saved. Try again or cancel to restore the previous settings.';

	/// en: 'Replace appearance settings?'
	String get replaceTitle => 'Replace appearance settings?';

	/// en: 'This version cannot read your saved appearance. Applying changes will replace those settings on this device.'
	String get replaceWarning => 'This version cannot read your saved appearance. Applying changes will replace those settings on this device.';

	/// en: 'Replace settings'
	String get replace => 'Replace settings';

	/// en: 'Brightness'
	String get brightness => 'Brightness';

	/// en: 'Light'
	String get light => 'Light';

	/// en: 'Dark'
	String get dark => 'Dark';

	/// en: 'System'
	String get system => 'System';

	/// en: 'In use now · {value}'
	String effective({required Object value}) => 'In use now · ${value}';

	/// en: 'Surfaces'
	String get surface => 'Surfaces';

	/// en: 'Neutral'
	String get neutral => 'Neutral';

	/// en: 'Tinted'
	String get tinted => 'Tinted';

	/// en: 'Deep black'
	String get black => 'Deep black';

	/// en: 'Deep black uses neutral surfaces in light mode.'
	String get darkOnly => 'Deep black uses neutral surfaces in light mode.';

	/// en: 'Neutral now. Deep black will return in dark mode.'
	String get rememberBlack => 'Neutral now. Deep black will return in dark mode.';

	/// en: 'Palette'
	String get palette => 'Palette';

	/// en: 'Preview with each palette’s own accent'
	String get paired => 'Preview with each palette’s own accent';

	/// en: 'Graphite'
	String get graphite => 'Graphite';

	/// en: 'Lime'
	String get lightGreen => 'Lime';

	/// en: 'Steel Blue'
	String get logisticOne => 'Steel Blue';

	/// en: 'Amber'
	String get openprofile => 'Amber';

	/// en: 'Copper'
	String get qrafthive => 'Copper';

	/// en: 'Raspberry'
	String get raspberry => 'Raspberry';

	/// en: 'Cobalt'
	String get tiesen => 'Cobalt';

	/// en: 'Catppuccin'
	String get catppuccin => 'Catppuccin';

	/// en: 'Fjord'
	String get fjord => 'Fjord';

	/// en: 'Sand'
	String get sand => 'Sand';

	/// en: 'Pine'
	String get evergreen => 'Pine';

	/// en: 'Monochrome'
	String get monochrome => 'Monochrome';

	/// en: 'Dark flavor'
	String get darkFlavor => 'Dark flavor';

	/// en: 'Light mode uses Latte'
	String get latte => 'Light mode uses Latte';

	/// en: 'Frappé'
	String get frappe => 'Frappé';

	/// en: 'Macchiato'
	String get macchiato => 'Macchiato';

	/// en: 'Mocha'
	String get mocha => 'Mocha';

	/// en: 'Custom'
	String get custom => 'Custom';

	/// en: 'Choose Palette to restore its accent.'
	String get paletteDefault => 'Choose Palette to restore its accent.';

	/// en: 'System color unavailable. Using the palette accent.'
	String get unavailable => 'System color unavailable. Using the palette accent.';

	/// en: 'Custom color'
	String get color => 'Custom color';

	/// en: 'Custom color · inactive'
	String get inactiveColor => 'Custom color · inactive';

	/// en: 'Editing this color switches the accent to Custom.'
	String get switchColorHint => 'Editing this color switches the accent to Custom.';

	/// en: 'Choose a swatch or enter #RRGGBB.'
	String get colorHint => 'Choose a swatch or enter #RRGGBB.';

	/// en: 'Graphite replaces the old default. To keep the former indigo, enter #473BB8.'
	String get legacyHint => 'Graphite replaces the old default. To keep the former indigo, enter #473BB8.';

	/// en: 'Enter # followed by six HEX digits.'
	String get invalid => 'Enter # followed by six HEX digits.';

	/// en: 'HEX color'
	String get hex => 'HEX color';

	/// en: 'Use {value}'
	String swatch({required Object value}) => 'Use ${value}';

	/// en: 'Effective accent · {value}'
	String effectiveColor({required Object value}) => 'Effective accent · ${value}';

	/// en: 'Customize color'
	String get picker => 'Customize color';

	/// en: 'Red'
	String get red => 'Red';

	/// en: 'Green'
	String get green => 'Green';

	/// en: 'Blue'
	String get blue => 'Blue';

	/// en: 'Artwork colors'
	String get artwork => 'Artwork colors';

	/// en: 'Only affects media details.'
	String get artworkHint => 'Only affects media details.';

	/// en: 'Detail preview'
	String get artworkSample => 'Detail preview';

	/// en: 'Density'
	String get density => 'Density';

	/// en: 'Compact'
	String get compact => 'Compact';

	/// en: 'Standard'
	String get standard => 'Standard';

	/// en: 'Comfortable'
	String get comfortable => 'Comfortable';

	/// en: 'Motion'
	String get motion => 'Motion';

	/// en: 'Device limits always apply.'
	String get motionHint => 'Device limits always apply.';

	/// en: 'Reduced'
	String get reduced => 'Reduced';
}

// Path: arrowsFlow
class Translations$arrowsFlow$en {
	Translations$arrowsFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Back — Alt+←'
	String get back => 'Back — Alt+←';

	/// en: 'Forward — Alt+→'
	String get forward => 'Forward — Alt+→';
}

// Path: backgroundJobs
class Translations$backgroundJobs$en {
	Translations$backgroundJobs$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Banner header showing how many titles need manual match disambiguation ({count})
	///
	/// en: '(one) {{count: num} title found where the match algorithm is not fully confident} (other) {Titles found where the match algorithm is not fully confident: {count: num}} (zero) {No titles require match verification}'
	String banner({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} title found where the match algorithm is not fully confident',
		other: 'Titles found where the match algorithm is not fully confident: ${count}',
		zero: 'No titles require match verification',
	);

	/// en: '(one) {{count: num} option} (other) {{count: num} options}'
	String candidateCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} option',
		other: '${count} options',
	);

	/// Button in the review modal to select a matching external candidate
	///
	/// en: 'Choose'
	String get choose => 'Choose';

	/// Close button on the background jobs modal
	///
	/// en: 'Close'
	String get close => 'Close';

	/// Button in the review modal to remove an unmatched entry from the library
	///
	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Title removed from the library'
	String get deletedToast => 'Title removed from the library';

	/// Button to inspect candidate details in match review
	///
	/// en: 'Details'
	String get details => 'Details';

	/// Notice explaining that incoming title {incoming} matches existing library entry {existing}
	///
	/// en: 'Possible duplicate: the incoming title "{incoming: String}" matches the existing "{existing: String}". Merge them to keep both sources in one card.'
	String duplicateIntro({required String incoming, required String existing}) => 'Possible duplicate: the incoming title "${incoming}" matches the existing "${existing}". Merge them to keep both sources in one card.';

	/// en: 'Keep as separate entry'
	String get duplicateKeep => 'Keep as separate entry';

	/// en: 'The title was kept as a separate entry.'
	String get duplicateKeepToast => 'The title was kept as a separate entry.';

	/// en: 'Merge sources'
	String get duplicateMerge => 'Merge sources';

	/// en: 'Sources merged: the duplicate was removed, its data moved to the existing title.'
	String get duplicateMergeToast => 'Sources merged: the duplicate was removed, its data moved to the existing title.';

	/// en: 'Find manually'
	String get findManually => 'Find manually';

	/// en: 'Franchise suggestions'
	String get franchiseSuggestions => 'Franchise suggestions';

	/// en: 'Fetch franchise relations'
	String get franchiseRelationsJob => 'Fetch franchise relations';

	/// en: 'Metadata matches'
	String get metadataMatches => 'Metadata matches';

	/// en: 'Proposed group'
	String get proposedFranchise => 'Proposed group';

	/// en: 'Existing group'
	String get existingFranchise => 'Existing group';

	/// en: 'Add to {title}'
	String franchiseTarget({required Object title}) => 'Add to ${title}';

	/// en: 'Group together'
	String get combineFranchise => 'Group together';

	/// en: 'Keep separate'
	String get doNotCombineFranchise => 'Keep separate';

	/// en: 'Go to review →'
	String get gotoReview => 'Go to review →';

	/// en: '1–4 — choose · S or Space — skip · Delete — delete'
	String get hotkeysHint => '1–4 — choose · S or Space — skip · Delete — delete';

	/// en: 'Keep all as is'
	String get keepAll => 'Keep all as is';

	/// en: 'Leave all titles unlinked'
	String get keepAllHelp => 'Leave all titles unlinked';

	/// en: 'Keep as is'
	String get keepAsIs => 'Keep as is';

	/// Toast shown after leaving {count} ambiguous titles unlinked
	///
	/// en: '(one) {{count: num} title left unlinked.} (other) {{count: num} titles left unlinked.} (zero) {No titles left unlinked.}'
	String keptToast({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} title left unlinked.',
		other: '${count} titles left unlinked.',
		zero: 'No titles left unlinked.',
	);

	/// en: 'Search the list…'
	String get listSearchPlaceholder => 'Search the list…';

	/// Similarity percentage badge on a candidate match row ({score})
	///
	/// en: '{score: num}% match'
	String matchScore({required num score}) => '${score}% match';

	/// en: 'No exact matches found. Use the "Find manually" button or keep the entry as is.'
	String get noCandidates => 'No exact matches found. Use the "Find manually" button or keep the entry as is.';

	/// en: 'Nothing found'
	String get noListResults => 'Nothing found';

	/// en: 'Open background processes'
	String get openProcesses => 'Open background processes';

	/// en: 'Open processes window'
	String get openWindow => 'Open processes window';

	/// Counter badge showing how many items need manual review ({count})
	///
	/// en: '(one) {Needs review: {count: num}} (other) {Needs review: {count: num}} (zero) {Needs review: {count: num}}'
	String pendingCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: 'Needs review: ${count}',
		other: 'Needs review: ${count}',
		zero: 'Needs review: ${count}',
	);

	/// Task queue progress text showing completed {current} out of {total} items
	///
	/// en: 'Progress: {current: num} / {total: num}'
	String progress({required num current, required num total}) => 'Progress: ${current} / ${total}';

	/// Failed job percentage indicator ({percent})
	///
	/// en: 'Failed · {percent: String}%'
	String progressPercentFailed({required String percent}) => 'Failed · ${percent}%';

	/// en: 'Review'
	String get refineBadge => 'Review';

	/// Estimated minutes remaining for a background enrichment job ({min})
	///
	/// en: '~{min: num} min remaining'
	String remainingMin({required num min}) => '~${min} min remaining';

	/// en: 'Auto-pick by priority'
	String get resolveAllPriority => 'Auto-pick by priority';

	/// en: 'Automatically link matches scoring {score: num}% or higher'
	String resolveAllPriorityHelp({required num score}) => 'Automatically link matches scoring ${score}% or higher';

	/// en: 'Choice saved. Data refreshes in the background.'
	String get resolvedAsyncToast => 'Choice saved. Data refreshes in the background.';

	/// Toast summarizing bulk auto-resolution: {applied} matched, {skipped} weak matches skipped
	///
	/// en: '(one) {Applied {applied: num} match automatically. Skipped titles with weak matches: {skipped: num}.} (other) {Applied {applied: num} matches automatically. Skipped titles with weak matches: {skipped: num}.} (zero) {Applied 0 matches automatically. Skipped titles with weak matches: {skipped: num}.}'
	String resolvedByPriorityToast({required num applied, required num skipped}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(applied,
		one: 'Applied ${applied} match automatically. Skipped titles with weak matches: ${skipped}.',
		other: 'Applied ${applied} matches automatically. Skipped titles with weak matches: ${skipped}.',
		zero: 'Applied 0 matches automatically. Skipped titles with weak matches: ${skipped}.',
	);

	/// Toast confirming that {title} was linked to the selected source
	///
	/// en: '"{title: String}" was linked to the chosen source.'
	String resolvedToast({required String title}) => '"${title}" was linked to the chosen source.';

	/// en: 'Search by title or paste direct link (AniList, Shikimori, MangaDex...)'
	String get searchPlaceholder => 'Search by title or paste direct link (AniList, Shikimori, MangaDex...)';

	/// en: 'Skip (next)'
	String get skipNext => 'Skip (next)';

	/// en: 'Manual search results'
	String get suggestions => 'Manual search results';

	/// en: 'Task queue'
	String get tabQueue => 'Task queue';

	/// en: 'Needs review'
	String get tabReview => 'Needs review';

	/// en: 'Enrichment runs with safe pauses (2.5 s between titles) so AniList, MangaDex and Shikimori never ban your IP for request spam. The process runs autonomously in the background — you can close this window and keep using the tracker.'
	String get throttleNotice => 'Enrichment runs with safe pauses (2.5 s between titles) so AniList, MangaDex and Shikimori never ban your IP for request spam. The process runs autonomously in the background — you can close this window and keep using the tracker.';

	/// en: 'Automatically link reliable matches (score ≥ 50)'
	String get attachReliableMatches => 'Automatically link reliable matches (score ≥ 50)';

	/// en: 'Keep all as is without linking'
	String get keepAllWithoutLink => 'Keep all as is without linking';

	/// en: 'Keep as is without linking'
	String get keepWithoutLink => 'Keep as is without linking';

	/// en: 'Click for details'
	String get candidateDetailsHint => 'Click for details';

	/// en: 'Remove the title from the library'
	String get deleteFromLibrary => 'Remove the title from the library';

	/// en: 'Search by Russian title'
	String get searchRussianTitle => 'Search by Russian title';

	/// en: 'Search by Latin title / romaji'
	String get searchRomajiTitle => 'Search by Latin title / romaji';

	/// en: 'ep.'
	String get episodeAbbreviation => 'ep.';

	/// en: 'ch.'
	String get chapterAbbreviation => 'ch.';
}

// Path: calendarFlow
class Translations$calendarFlow$en {
	Translations$calendarFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Couldn’t refresh catch-up deadlines. Counts may be out of date.'
	String get deadlinesFailed => 'Couldn’t refresh catch-up deadlines. Counts may be out of date.';
}

// Path: card
class Translations$card$en {
	Translations$card$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Chapter progress on a media card: {current} of {total} chapters (0 shows em-dash)
	///
	/// en: '(one) {{current: num} / {total: num} ch.} (other) {{current: num} / {total: num} ch.} (zero) {{current: num} / — ch.}'
	String chapters({required num total, required num current}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total,
		one: '${current} / ${total} ch.',
		other: '${current} / ${total} ch.',
		zero: '${current} / — ch.',
	);

	/// Total chapters label in details: {total} chapters (0 shows em-dash)
	///
	/// en: '(one) {{total: num} ch.} (other) {{total: num} ch.} (zero) {— ch.}'
	String chaptersTotal({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total,
		one: '${total} ch.',
		other: '${total} ch.',
		zero: '— ch.',
	);

	/// Confirmation prompt before deleting {title} from the library
	///
	/// en: 'Delete “{title: String}”?'
	String confirmDelete({required String title}) => 'Delete “${title}”?';

	/// Toast title after copying title or cover from a media card
	///
	/// en: 'Copied!'
	String get copiedToast => 'Copied!';

	/// en: 'Decrease progress'
	String get decrement => 'Decrease progress';

	/// Accessibility label for deleting media card {title}
	///
	/// en: 'Delete {title: String}'
	String deleteAria({required String title}) => 'Delete ${title}';

	/// Episode progress on a media card: {current} of {total} episodes (0 shows em-dash)
	///
	/// en: '(one) {{current: num} / {total: num} ep.} (other) {{current: num} / {total: num} ep.} (zero) {{current: num} / — ep.}'
	String episodes({required num total, required num current}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total,
		one: '${current} / ${total} ep.',
		other: '${current} / ${total} ep.',
		zero: '${current} / — ep.',
	);

	/// Total episodes label in details: {total} episodes (0 shows em-dash)
	///
	/// en: '(one) {{total: num} ep.} (other) {{total: num} ep.} (zero) {— ep.}'
	String episodesTotal({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total,
		one: '${total} ep.',
		other: '${total} ep.',
		zero: '— ep.',
	);

	/// Played hours badge on a game card ({hours})
	///
	/// en: '{hours: num} h'
	String hours({required num hours}) => '${hours} h';

	/// en: 'Increase progress'
	String get increment => 'Increase progress';

	/// Movie runtime badge on a card ({minutes})
	///
	/// en: '{minutes: num} min'
	String movie({required num minutes}) => '${minutes} min';

	/// Accessibility label for opening the detail view of {title}
	///
	/// en: 'Open {title: String}'
	String openDetails({required String title}) => 'Open ${title}';

	/// Page progress on a book card: {current} of {total} pages
	///
	/// en: '{current: num} / {total: num} pp.'
	String pages({required num current, required num total}) => '${current} / ${total} pp.';

	/// Total pages label in details: {total} pages (0 shows em-dash)
	///
	/// en: '(one) {{total: num} pp.} (other) {{total: num} pp.} (zero) {—}'
	String pagesTotal({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total,
		one: '${total} pp.',
		other: '${total} pp.',
		zero: '—',
	);

	/// Current volume badge on a book or manga card ({volume})
	///
	/// en: 'Volume {volume: num}'
	String volume({required num volume}) => 'Volume ${volume}';
}

// Path: chronicleCycles
class Translations$chronicleCycles$en {
	Translations$chronicleCycles$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'To inspect or correct a cycle, open its title and choose History and repeats.'
	String get editHint => 'To inspect or correct a cycle, open its title and choose History and repeats.';

	/// en: 'Showing part of the timeline. Load more entries'
	String get more => 'Showing part of the timeline. Load more entries';
}

// Path: closeAppModal
class Translations$closeAppModal$en {
	Translations$closeAppModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Apply'
	String get apply => 'Apply';

	/// en: 'The interface closes, the server keeps running in the background, and the tray icon stays.'
	String get backgroundDescription => 'The interface closes, the server keeps running in the background, and the tray icon stays.';

	/// en: 'Minimize to tray'
	String get backgroundTitle => 'Minimize to tray';

	/// en: 'Tsundoku runs in the background — see the tray icon. You can close this tab.'
	String get backgroundToast => 'Tsundoku runs in the background — see the tray icon. You can close this tab.';

	/// Cancel button on exit/tray prompt modal
	///
	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Exit'
	String get confirmExit => 'Exit';

	/// en: 'Minimize'
	String get confirmTray => 'Minimize';

	/// en: 'Stops the server, closes the window, and removes the tray icon.'
	String get exitDescription => 'Stops the server, closes the window, and removes the tray icon.';

	/// en: 'Exit Tsundoku completely'
	String get exitTitle => 'Exit Tsundoku completely';

	/// en: 'This choice applies once. The window close button still follows Settings → App.'
	String get forcePromptHint => 'This choice applies once. The window close button still follows Settings → App.';

	/// en: 'Remember my choice'
	String get rememberChoice => 'Remember my choice';

	/// en: 'You can close this tab'
	String get stoppedDescription => 'You can close this tab';

	/// en: 'Tsundoku has stopped'
	String get stoppedTitle => 'Tsundoku has stopped';

	/// en: 'Tsundoku Power'
	String get title => 'Tsundoku Power';
}

// Path: common
class Translations$common$en {
	Translations$common$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Primary button label to add a new item or entry
	///
	/// en: 'Add'
	String get add => 'Add';

	/// Button loading label while a new item is being added
	///
	/// en: 'Adding…'
	String get adding => 'Adding…';

	/// Navigation button to return to the previous view
	///
	/// en: 'Back'
	String get back => 'Back';

	/// Dialog or form action button to abort without saving
	///
	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// Button or tooltip to close a modal or panel
	///
	/// en: 'Close'
	String get close => 'Close';

	/// Button to collapse an expanded section or card
	///
	/// en: 'Collapse'
	String get collapse => 'Collapse';

	/// Badge shown on features that are not yet implemented
	///
	/// en: 'Coming soon'
	String get comingSoon => 'Coming soon';

	/// Short confirmation shown after copying text to clipboard
	///
	/// en: 'Copied!'
	String get copied => 'Copied!';

	/// Button label to copy a value to clipboard
	///
	/// en: 'Copy'
	String get copy => 'Copy';

	/// Destructive action button to remove an item
	///
	/// en: 'Delete'
	String get delete => 'Delete';

	/// Button or link to open the full detail page of an item
	///
	/// en: 'Details'
	String get details => 'Details';

	/// Button to expand a collapsed section or card
	///
	/// en: 'Expand'
	String get expand => 'Expand';

	/// Generic loading indicator text
	///
	/// en: 'Loading…'
	String get loading => 'Loading…';

	/// Empty-state placeholder when no data is available
	///
	/// en: 'No data yet'
	String get noData => 'No data yet';

	/// Button to re-run a failed network request or action
	///
	/// en: 'Retry'
	String get retry => 'Retry';

	/// Primary button to persist form changes
	///
	/// en: 'Save'
	String get save => 'Save';

	/// en: 'Ctrl K'
	String get searchShortcut => 'Ctrl K';

	/// Button loading label while changes are being saved
	///
	/// en: 'Saving…'
	String get saving => 'Saving…';

	/// en: 'Open in browser'
	String get openInBrowser => 'Open in browser';

	/// en: 'Open trailer in browser'
	String get openTrailerInBrowser => 'Open trailer in browser';

	/// en: 'Trailer — {title: String}'
	String trailerFrameTitle({required String title}) => 'Trailer — ${title}';
}

// Path: confirmDialog
class Translations$confirmDialog$en {
	Translations$confirmDialog$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Confirm'
	String get confirm => 'Confirm';

	/// en: 'This action cannot be undone.'
	String get irreversible => 'This action cannot be undone.';

	/// en: 'Remember my choice'
	String get rememberForever => 'Remember my choice';

	/// en: 'Remember for 1 hour'
	String get rememberHour => 'Remember for 1 hour';
}

// Path: contextMenu
class Translations$contextMenu$en {
	Translations$contextMenu$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Background jobs'
	String get backgroundJobs => 'Background jobs';

	/// en: 'Console logs'
	String get consoleLogs => 'Console logs';

	/// en: 'Copy'
	String get copy => 'Copy';

	/// en: 'Copy cover link'
	String get copyCoverUrl => 'Copy cover link';

	/// en: 'Copy image to clipboard'
	String get copyImage => 'Copy image to clipboard';

	/// en: 'Copy link'
	String get copyLink => 'Copy link';

	/// en: 'Copy title'
	String get copyTitle => 'Copy title';

	/// en: 'Cover blurred'
	String get coverHidden => 'Cover blurred';

	/// en: 'Hide cover (blur)'
	String get hideCover => 'Hide cover (blur)';

	/// en: 'Show cover'
	String get showCover => 'Show cover';

	/// en: 'Rating'
	String get rating => 'Rating';

	/// en: 'Link copied'
	String get linkCopied => 'Link copied';

	/// en: 'Open data folder'
	String get openDataDir => 'Open data folder';

	/// en: 'Open in browser (Zen)'
	String get openInBrowser => 'Open in browser (Zen)';

	/// en: 'Open link in browser'
	String get openLinkInBrowser => 'Open link in browser';

	/// Context menu item to open the title page on external provider {source}
	///
	/// en: 'Open on {source: String}'
	String openOnSource({required String source}) => 'Open on ${source}';

	/// en: 'Open title folder'
	String get openTitleFolder => 'Open title folder';

	/// en: 'Local poster file not found'
	String get posterMissing => 'Local poster file not found';

	/// en: 'Random title'
	String get randomTitle => 'Random title';

	/// en: 'Reload page'
	String get reloadPage => 'Reload page';

	/// en: 'Reveal poster file in file manager'
	String get revealPoster => 'Reveal poster file in file manager';

	/// en: 'Revealed in file manager'
	String get revealed => 'Revealed in file manager';

	/// en: 'Save poster as…'
	String get savePosterAs => 'Save poster as…';

	/// en: 'Search external source'
	String get searchExternal => 'Search external source';

	/// en: 'Search in library'
	String get searchInLibrary => 'Search in library';

	/// en: 'Context menu'
	String get title => 'Context menu';
}

// Path: controlsFlow
class Translations$controlsFlow$en {
	Translations$controlsFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Use source blur setting'
	String get inheritCoverBlur => 'Use source blur setting';
}

// Path: coversModal
class Translations$coversModal$en {
	Translations$coversModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Active'
	String get activeBadge => 'Active';

	/// Action button to add a cover by URL or file
	///
	/// en: 'Add'
	String get addAction => 'Add';

	/// en: 'URL'
	String get addByUrl => 'URL';

	/// en: 'Add cover'
	String get addCover => 'Add cover';

	/// Button submitting {count} queued cover URLs
	///
	/// en: 'Add cover ({count: int})'
	String addCoverWithCount({required int count}) => 'Add cover (${count})';

	/// en: 'Added'
	String get addedAt => 'Added';

	/// Cancel button on cover deletion confirmation
	///
	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Choose image'
	String get chooseFile => 'Choose image';

	/// Close button on the cover manager modal
	///
	/// en: 'Close'
	String get close => 'Close';

	/// en: 'Cover added'
	String get coverAdded => 'Cover added';

	/// en: 'Cover deleted'
	String get coverDeleted => 'Cover deleted';

	/// en: 'Cover selected'
	String get coverSelected => 'Cover selected';

	/// en: 'Cover uploaded'
	String get coverUploaded => 'Cover uploaded';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Delete this cover?'
	String get deleteConfirm => 'Delete this cover?';

	/// Confirm button to delete a saved cover
	///
	/// en: 'Delete'
	String get deleteConfirmBtn => 'Delete';

	/// Short confirmation title when deleting a cover
	///
	/// en: 'Delete?'
	String get deleteShortConfirm => 'Delete?';

	/// en: 'Downloading…'
	String get downloading => 'Downloading…';

	/// en: 'Volume covers'
	String get fetchVolumes => 'Volume covers';

	/// en: 'Fetching volumes…'
	String get fetchingVolumes => 'Fetching volumes…';

	/// en: 'No saved covers'
	String get noCovers => 'No saved covers';

	/// en: 'Covers'
	String get openCovers => 'Covers';

	/// en: 'Select'
	String get select => 'Select';

	/// en: 'Selected'
	String get selected => 'Selected';

	/// en: 'Set as active'
	String get setAsActive => 'Set as active';

	/// en: 'Source'
	String get source => 'Source';

	/// en: 'Manage covers'
	String get title => 'Manage covers';

	/// en: 'File'
	String get uploadFile => 'File';

	/// en: 'Uploading…'
	String get uploading => 'Uploading…';

	/// en: 'https://example.com/cover.jpg'
	String get urlPlaceholder => 'https://example.com/cover.jpg';

	/// en: 'Volume covers loaded'
	String get volumesLoaded => 'Volume covers loaded';
}

// Path: createModal
class Translations$createModal$en {
	Translations$createModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Enter a score from 1 to 10 or leave it blank.'
	String get invalidScore => 'Enter a score from 1 to 10 or leave it blank.';

	/// en: 'Could not load the details for editing.'
	String get detailLoadFailed => 'Could not load the details for editing.';

	late final Translations$createModal$actions$en actions = Translations$createModal$actions$en.internal(_root);

	/// en: 'Add season'
	String get addSeason => 'Add season';

	late final Translations$createModal$altTitlesModule$en altTitlesModule = Translations$createModal$altTitlesModule$en.internal(_root);

	/// en: 'Edit Media'
	String get editTitle => 'Edit Media';

	/// Season row episode count label ({count})
	///
	/// en: 'Episodes: {count: int}'
	String episodesCountLabel({required int count}) => 'Episodes: ${count}';

	/// en: 'New entry'
	String get eyebrow => 'New entry';

	/// en: 'Editing'
	String get eyebrowEdit => 'Editing';

	late final Translations$createModal$fields$en fields = Translations$createModal$fields$en.internal(_root);
	late final Translations$createModal$imagesModule$en imagesModule = Translations$createModal$imagesModule$en.internal(_root);
	late final Translations$createModal$modules$en modules = Translations$createModal$modules$en.internal(_root);
	late final Translations$createModal$placeholders$en placeholders = Translations$createModal$placeholders$en.internal(_root);

	/// Remove a season row in the TV show form
	///
	/// en: 'Delete'
	String get removeSeason => 'Delete';

	/// Season chip label with season number ({number})
	///
	/// en: 'Season {number: int}'
	String seasonNumber({required int number}) => 'Season ${number}';

	/// Season row header with number ({number}) and custom title ({title})
	///
	/// en: 'Season {number: int} — {title: String}'
	String seasonNumberWithTitle({required int number, required String title}) => 'Season ${number} — ${title}';

	/// en: 'Seasons are edited on the show's page'
	String get seasonsReadonly => 'Seasons are edited on the show\'s page';

	/// en: 'Add media'
	String get title => 'Add media';

	late final Translations$createModal$validation$en validation = Translations$createModal$validation$en.internal(_root);
	late final Translations$createModal$workspaceWindow$en workspaceWindow = Translations$createModal$workspaceWindow$en.internal(_root);
}

// Path: creator
class Translations$creator$en {
	Translations$creator$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Author'
	String get author => 'Author';

	/// en: 'Average score'
	String get averageScore => 'Average score';

	/// Creator card counter showing {completed} finished works out of {total}
	///
	/// en: 'Completed: {completed: num} of {total: num}'
	String completedOf({required num completed, required num total}) => 'Completed: ${completed} of ${total}';

	/// en: 'Developer'
	String get developer => 'Developer';

	/// en: 'Director'
	String get director => 'Director';

	/// en: 'In your library'
	String get inLibrary => 'In your library';

	/// en: 'Loading creator stats…'
	String get loading => 'Loading creator stats…';

	/// en: 'Mangaka'
	String get mangaka => 'Mangaka';

	/// en: 'Network'
	String get network => 'Network';

	/// en: 'Creator information is not available yet'
	String get noCreator => 'Creator information is not available yet';

	/// en: 'This is the only work by this creator in your library'
	String get noOtherItems => 'This is the only work by this creator in your library';

	/// en: 'Other works in your library'
	String get otherWorks => 'Other works in your library';

	/// en: 'Search for more works'
	String get searchMore => 'Search for more works';

	/// en: 'Staff'
	String get staffHeading => 'Staff';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// Number of works by this creator in the user library ({count})
	///
	/// en: '(one) {{count: num} title} (other) {{count: num} titles} (zero) {0 titles}'
	String titlesCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} title',
		other: '${count} titles',
		zero: '0 titles',
	);
}

// Path: cycleStats
class Translations$cycleStats$en {
	Translations$cycleStats$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Completions and repeats'
	String get title => 'Completions and repeats';

	/// en: 'All time'
	String get all => 'All time';

	/// en: 'By year'
	String get year => 'By year';

	/// en: 'Previous year'
	String get previous => 'Previous year';

	/// en: 'Next year'
	String get next => 'Next year';

	/// en: 'Whole year'
	String get whole => 'Whole year';

	/// en: 'Distinct works completed'
	String get works => 'Distinct works completed';

	/// en: 'Completed cycles'
	String get cycles => 'Completed cycles';

	/// en: 'Repeat completions'
	String get repeated => 'Repeat completions';

	/// en: 'Abandoned cycles'
	String get dropped => 'Abandoned cycles';

	/// en: 'Completions without dates (all time)'
	String get unknown => 'Completions without dates (all time)';

	/// en: 'Each work counts once per period. A repeat is a completion after an earlier finish, even in a different year. Undated finishes only count in All time.'
	String get help => 'Each work counts once per period. A repeat is a completion after an earlier finish, even in a different year. Undated finishes only count in All time.';

	/// en: 'Activity across all cycles'
	String get activity => 'Activity across all cycles';

	/// en: 'Lifetime totals include unfinished and abandoned cycles. Only recorded counters are shown. Viewing time uses known runtimes. Steam hours count once per game.'
	String get units => 'Lifetime totals include unfinished and abandoned cycles. Only recorded counters are shown. Viewing time uses known runtimes. Steam hours count once per game.';

	/// en: 'Estimated viewing minutes'
	String get minutes => 'Estimated viewing minutes';

	/// en: 'Volumes read'
	String get volumes => 'Volumes read';

	/// en: 'Manual playtime (hours)'
	String get manual => 'Manual playtime (hours)';

	/// en: 'Steam lifetime hours'
	String get steam => 'Steam lifetime hours';
}

// Path: cycles
class Translations$cycles$en {
	Translations$cycles$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'History and repeats'
	String get heading => 'History and repeats';

	/// en: 'Read again'
	String get read => 'Read again';

	/// en: 'Watch again'
	String get watch => 'Watch again';

	/// en: 'Play again'
	String get play => 'Play again';

	/// en: 'Watched again'
	String get watched => 'Watched again';

	/// en: 'Current cycle {number: num}'
	String current({required num number}) => 'Current cycle ${number}';

	/// en: 'Latest cycle {number: num}'
	String latest({required num number}) => 'Latest cycle ${number}';

	/// en: 'Cycle {number: num}'
	String past({required num number}) => 'Cycle ${number}';

	/// en: 'Previous cycles'
	String get earlier => 'Previous cycles';

	/// en: '(one) {{count: num} completed reading} (other) {{count: num} completed readings}'
	String readCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} completed reading',
		other: '${count} completed readings',
	);

	/// en: '(one) {{count: num} completed viewing} (other) {{count: num} completed viewings}'
	String watchCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} completed viewing',
		other: '${count} completed viewings',
	);

	/// en: '(one) {{count: num} completed playthrough} (other) {{count: num} completed playthroughs}'
	String playCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} completed playthrough',
		other: '${count} completed playthroughs',
	);

	/// en: '{summary: String}, including repeats'
	String includingRepeats({required String summary}) => '${summary}, including repeats';

	/// en: 'Update progress and status on the detail page.'
	String get continueHint => 'Update progress and status on the detail page.';

	/// en: 'Start date'
	String get start => 'Start date';

	/// en: 'End date'
	String get finish => 'End date';

	/// en: 'Unknown'
	String get unknown => 'Unknown';

	/// en: 'Clear {label: String}'
	String clear({required String label}) => 'Clear ${label}';

	/// en: 'The current cycle will move to history. Progress starts over and the active status changes to In progress. Current-status filters and existing goals may change.'
	String get startHint => 'The current cycle will move to history. Progress starts over and the active status changes to In progress. Current-status filters and existing goals may change.';

	/// en: 'Save another completed viewing on the selected day. The earlier viewing stays in history.'
	String get filmHint => 'Save another completed viewing on the selected day. The earlier viewing stays in history.';

	/// en: 'You already have a completion on this day. Confirm to count another one.'
	String get sameDay => 'You already have a completion on this day. Confirm to count another one.';

	/// en: 'Only this past cycle will change. Changing dates or status can affect completion counts and annual goals.'
	String get editHint => 'Only this past cycle will change. Changing dates or status can affect completion counts and annual goals.';

	/// en: 'Remove latest repeat'
	String get remove => 'Remove latest repeat';

	/// en: 'This removes the latest cycle and its progress. The previous cycle will become current. The work, notes and rating will stay.'
	String get removeHint => 'This removes the latest cycle and its progress. The previous cycle will become current. The work, notes and rating will stay.';

	/// en: 'Will be restored'
	String get restore => 'Will be restored';

	/// en: 'Undo repeat'
	String get undo => 'Undo repeat';

	/// en: 'Cycle saved'
	String get saved => 'Cycle saved';

	/// en: 'Previous cycle restored'
	String get removed => 'Previous cycle restored';

	/// en: 'Older cycles'
	String get older => 'Older cycles';

	/// en: 'Newer cycles'
	String get newer => 'Newer cycles';

	/// en: 'Edit cycle {number: num}'
	String correct({required num number}) => 'Edit cycle ${number}';

	/// en: 'Progress not recorded'
	String get noData => 'Progress not recorded';

	/// en: 'Pages'
	String get pages => 'Pages';

	/// en: 'Volumes'
	String get volumes => 'Volumes';

	/// en: 'Chapters'
	String get chapters => 'Chapters';

	/// en: 'Episodes'
	String get episodes => 'Episodes';

	/// en: 'Hours played'
	String get hours => 'Hours played';

	/// en: 'Cumulative hours (all playthroughs)'
	String get steam => 'Cumulative hours (all playthroughs)';

	/// en: 'Duration (min)'
	String get duration => 'Duration (min)';

	/// en: 'Episode duration (min)'
	String get episodeLength => 'Episode duration (min)';

	/// en: 'Volume {number: num}'
	String volume({required num number}) => 'Volume ${number}';

	/// en: 'Season {number: num}'
	String season({required num number}) => 'Season ${number}';

	/// en: 'Could not load cycle history.'
	String get loadFailed => 'Could not load cycle history.';

	/// en: 'Could not confirm the change. Reload history before trying again.'
	String get unknownWrite => 'Could not confirm the change. Reload history before trying again.';

	/// en: 'This work has changed. Check the latest history before editing again.'
	String get stale => 'This work has changed. Check the latest history before editing again.';

	/// en: 'Check the progress and dates. Cycles must follow each other in order.'
	String get invalid => 'Check the progress and dates. Cycles must follow each other in order.';

	/// en: 'Reload history'
	String get reload => 'Reload history';

	/// en: 'History is unavailable. Check that the server supports repeats and that the work still exists.'
	String get unavailable => 'History is unavailable. Check that the server supports repeats and that the work still exists.';

	/// en: 'Edit past cycle {number: num}'
	String editing({required num number}) => 'Edit past cycle ${number}';

	/// en: 'This server did not allow the operation.'
	String get denied => 'This server did not allow the operation.';

	/// en: 'Enter a valid whole number'
	String get bounds => 'Enter a valid whole number';

	/// en: 'Reload and discard draft'
	String get dismissDraft => 'Reload and discard draft';
}

// Path: detail
class Translations$detail$en {
	Translations$detail$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Change the status of “{title}”?'
	String confirmProgressReset({required Object title}) => 'Change the status of “${title}”?';

	/// en: 'All tracked progress will be reset to zero. Current progress is {progress}.'
	String progressResetWarning({required Object progress}) => 'All tracked progress will be reset to zero. Current progress is ${progress}.';

	/// en: 'More actions'
	String get actionsMore => 'More actions';

	/// en: 'Actions'
	String get actionsTitle => 'Actions';

	/// en: 'Activity'
	String get activity => 'Activity';

	late final Translations$detail$activityModal$en activityModal = Translations$detail$activityModal$en.internal(_root);

	/// en: '+ Add personal notes or impressions'
	String get addNoteHint => '+ Add personal notes or impressions';

	/// en: 'Add to lists'
	String get addToLists => 'Add to lists';

	/// en: 'Add volume'
	String get addVolume => 'Add volume';

	/// en: 'Alternative titles'
	String get altTitlesLabel => 'Alternative titles';

	/// en: 'Show less'
	String get altTitlesLess => 'Show less';

	/// Overflow chip showing how many additional alternative titles are hidden ({count})
	///
	/// en: '+{count: num} more'
	String altTitlesMore({required num count}) => '+${count} more';

	/// en: 'Titles ({count: num})'
	String altTitlesTab({required num count}) => 'Titles (${count})';

	/// Button to apply the detailed criteria score
	///
	/// en: 'Apply'
	String get applyScore => 'Apply';

	/// en: 'Check for updates'
	String get autoRefreshCheckNow => 'Check for updates';

	/// en: 'Default'
	String get autoRefreshDefault => 'Default';

	/// en: 'Disabled'
	String get autoRefreshDisabled => 'Disabled';

	/// en: 'Auto-check finished'
	String get autoRefreshDone => 'Auto-check finished';

	/// en: 'Release finished'
	String get autoRefreshFinished => 'Release finished';

	/// en: 'Auto-check disabled'
	String get autoRefreshFinishedHint => 'Auto-check disabled';

	/// en: '(one) {Every {days: num} day} (other) {Every {days: num} days}'
	String autoRefreshFixedInterval({required num days}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(days,
		one: 'Every ${days} day',
		other: 'Every ${days} days',
	);

	/// en: 'On hiatus'
	String get autoRefreshHiatus => 'On hiatus';

	/// Auto-refresh cadence label in days ({days})
	///
	/// en: '(one) {every {days: num} day} (other) {every {days: num} days}'
	String autoRefreshInterval({required num days}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(days,
		one: 'every ${days} day',
		other: 'every ${days} days',
	);

	/// en: 'Configure auto-refresh'
	String get autoRefreshSettings => 'Configure auto-refresh';

	/// en: 'Auto-refresh'
	String get autoRefreshTitle => 'Auto-refresh';

	/// Back button on media detail header
	///
	/// en: 'Back'
	String get backToLibrary => 'Back';

	/// en: 'All episodes watched'
	String get bannerCompleted => 'All episodes watched';

	/// en: 'Next episode'
	String get bannerNextEpisode => 'Next episode';

	/// Episodes tab banner highlighting next unwatched {season} and {episode}
	///
	/// en: 'Next episode S{season: int}E{episode: int}'
	String bannerNextEpisodeTag({required int season, required int episode}) => 'Next episode S${season}E${episode}';

	/// en: 'Detailed'
	String get byCriteria => 'Detailed';

	/// en: 'Cached for 30 days'
	String get cachedForDays => 'Cached for 30 days';

	/// en: 'Cast'
	String get castTitle => 'Cast';

	/// Button to switch the linked external source for this title
	///
	/// en: 'Change source'
	String get changeSource => 'Change source';

	/// en: 'Source changed.'
	String get sourceChanged => 'Source changed.';

	/// en: 'Chapters'
	String get chaptersLabel => 'Chapters';

	/// en: 'Characters'
	String get charactersTitle => 'Characters';

	/// Button to clear the user rating of a title
	///
	/// en: 'Clear'
	String get clearRating => 'Clear';

	/// en: 'Collapse'
	String get collapse => 'Collapse';

	/// Combobox option to use the custom typed value {value}
	///
	/// en: 'Use “{value: String}”'
	String comboUseTyped({required String value}) => 'Use “${value}”';

	/// en: 'Compact view'
	String get compactViewTooltip => 'Compact view';

	/// en: 'Country'
	String get countryOfOrigin => 'Country';

	/// en: 'Current title'
	String get currentTitleBadge => 'Current title';

	/// en: 'Average'
	String get detailedAverage => 'Average';

	/// Label before average criteria score
	///
	/// en: 'Average:'
	String get detailedAverageLabel => 'Average:';

	/// en: 'Detailed score'
	String get detailedScoreTitle => 'Detailed score';

	/// en: 'Details'
	String get detailsTitle => 'Details';

	/// en: 'Runtime'
	String get durationLabel => 'Runtime';

	/// en: 'End date'
	String get endDateLabel => 'End date';

	/// en: 'Ended'
	String get endedLabel => 'Ended';

	/// Fallback title for an unnamed episode number {episode}
	///
	/// en: 'Episode {episode: num}'
	String episodeTitle({required num episode}) => 'Episode ${episode}';

	/// en: 'Episodes'
	String get episodesLabel => 'Episodes';

	/// en: 'Database rating'
	String get externalRating => 'Database rating';

	/// en: 'No data'
	String get externalRatingEmpty => 'No data';

	/// en: 'Media details'
	String get eyebrow => 'Media details';

	/// Manga chapter count chip in Quick Facts ({count})
	///
	/// en: '(one) {{count: num} chapter} (other) {{count: num} chapters}'
	String factsChapters({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} chapter',
		other: '${count} chapters',
	);

	/// Series episode count chip in Quick Facts ({count})
	///
	/// en: '(one) {{count: num} episode} (other) {{count: num} episodes}'
	String factsEpisodes({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} episode',
		other: '${count} episodes',
	);

	/// Game progress in hours, pluralized by {count} and displayed as {displayCount}
	///
	/// en: '(one) {{displayCount: String} hour} (other) {{displayCount: String} hours}'
	String factsHours({required num count, required String displayCount}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${displayCount} hour',
		other: '${displayCount} hours',
	);

	/// Episode runtime chip in Quick Facts ({minutes})
	///
	/// en: '{minutes: int} min / ep'
	String factsMinPerEp({required int minutes}) => '${minutes} min / ep';

	/// Movie runtime chip in Quick Facts ({minutes})
	///
	/// en: '{minutes: int} min'
	String factsMinutes({required int minutes}) => '${minutes} min';

	/// Book page count chip in Quick Facts ({count})
	///
	/// en: '(one) {{count: num} page} (other) {{count: num} pages}'
	String factsPages({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} page',
		other: '${count} pages',
	);

	/// Manga volume count chip in Quick Facts ({count})
	///
	/// en: '(one) {{count: num} volume} (other) {{count: num} volumes}'
	String factsVolumes({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} volume',
		other: '${count} volumes',
	);

	/// en: 'Attach file'
	String get filesAttach => 'Attach file';

	/// en: 'Failed to attach the file'
	String get filesAttachFailed => 'Failed to attach the file';

	/// en: 'File attached'
	String get filesAttached => 'File attached';

	/// en: 'Delete file'
	String get filesDelete => 'Delete file';

	/// Confirmation dialog asking whether to delete attached file {name} from disk
	///
	/// en: 'Delete the file “{name: String}” from disk?'
	String filesDeleteConfirm({required String name}) => 'Delete the file “${name}” from disk?';

	/// Confirm button in attached file delete dialog
	///
	/// en: 'Delete'
	String get filesDeleteConfirmBtn => 'Delete';

	/// en: 'Failed to delete the file'
	String get filesDeleteFailed => 'Failed to delete the file';

	/// en: 'File deleted'
	String get filesDeleted => 'File deleted';

	/// en: 'Download'
	String get filesDownload => 'Download';

	/// en: 'Drop the file to attach it'
	String get filesDropHere => 'Drop the file to attach it';

	/// en: 'No attached files yet. Drop a file here or click “Attach file”.'
	String get filesEmpty => 'No attached files yet. Drop a file here or click “Attach file”.';

	/// en: 'Open in system app'
	String get filesOpen => 'Open in system app';

	/// en: 'Failed to open the file in a system app'
	String get filesOpenFailed => 'Failed to open the file in a system app';

	/// en: 'File opened in a system app'
	String get filesOpened => 'File opened in a system app';

	/// Formatted attachment file size in bytes ({bytes})
	///
	/// en: '{bytes: num} B'
	String filesSizeBytes({required num bytes}) => '${bytes} B';

	/// Formatted attachment file size in kilobytes ({size})
	///
	/// en: '{size: String} KB'
	String filesSizeKb({required String size}) => '${size} KB';

	/// Formatted attachment file size in megabytes ({size})
	///
	/// en: '{size: String} MB'
	String filesSizeMb({required String size}) => '${size} MB';

	/// en: 'Files & documents'
	String get filesTitle => 'Files & documents';

	/// en: 'Uploading file…'
	String get filesUploading => 'Uploading file…';

	/// en: 'Fill missing data…'
	String get fillMissing => 'Fill missing data…';

	/// Cancel button in Fill Missing Data modal
	///
	/// en: 'Cancel'
	String get fillMissingCancel => 'Cancel';

	/// en: 'Empty fields filled from the source.'
	String get fillMissingDone => 'Empty fields filled from the source.';

	/// en: 'Only empty fields are filled from the chosen source. Anything already filled stays as is.'
	String get fillMissingHint => 'Only empty fields are filled from the chosen source. Anything already filled stays as is.';

	/// en: 'Filling gaps…'
	String get fillMissingRunning => 'Filling gaps…';

	/// en: 'Source'
	String get fillMissingSource => 'Source';

	/// en: 'Could not load the source list.'
	String get fillMissingSourcesFailed => 'Could not load the source list.';

	/// en: 'Fill missing data'
	String get fillMissingTitle => 'Fill missing data';

	/// en: 'Anime'
	String get formatAnime => 'Anime';

	/// en: 'Book'
	String get formatBook => 'Book';

	/// en: 'Game'
	String get formatGame => 'Game';

	/// en: 'Format'
	String get formatLabel => 'Format';

	/// en: 'Manga'
	String get formatManga => 'Manga';

	/// en: 'Movie'
	String get formatMovie => 'Movie';

	/// en: 'Series'
	String get formatSeries => 'Series';

	late final Translations$detail$formats$en formats = Translations$detail$formats$en.internal(_root);

	/// Sequence badge on a franchise timeline entry ({part})
	///
	/// en: 'Part {part: num}'
	String franchisePart({required num part}) => 'Part ${part}';

	/// en: 'Prequel'
	String get franchisePrequel => 'Prequel';

	/// en: 'Sequel'
	String get franchiseSequel => 'Sequel';

	/// en: 'Franchise & timeline'
	String get franchiseTitle => 'Franchise & timeline';

	/// en: 'Failed to copy the image'
	String get galleryCopyFailed => 'Failed to copy the image';

	/// en: 'Copy image to clipboard'
	String get galleryCopyImage => 'Copy image to clipboard';

	/// en: 'Copy link'
	String get galleryCopyUrl => 'Copy link';

	/// en: 'Delete from gallery'
	String get galleryDelete => 'Delete from gallery';

	/// en: 'Remove this screenshot from the gallery?'
	String get galleryDeleteConfirm => 'Remove this screenshot from the gallery?';

	/// Confirm button in gallery screenshot delete dialog
	///
	/// en: 'Delete'
	String get galleryDeleteConfirmBtn => 'Delete';

	/// en: 'Failed to delete the screenshot'
	String get galleryDeleteFailed => 'Failed to delete the screenshot';

	/// en: 'Screenshot deleted'
	String get galleryDeleted => 'Screenshot deleted';

	/// en: 'Failed to download the image'
	String get galleryDownloadFailed => 'Failed to download the image';

	/// en: 'Download image'
	String get galleryDownloadImage => 'Download image';

	/// en: 'The gallery is empty. Press Ctrl+V to paste a screenshot from the clipboard.'
	String get galleryEmpty => 'The gallery is empty. Press Ctrl+V to paste a screenshot from the clipboard.';

	/// en: 'Image copied to the clipboard'
	String get galleryImageCopied => 'Image copied to the clipboard';

	/// en: 'Tip: paste a screenshot straight from the clipboard — Ctrl+V'
	String get galleryPasteHint => 'Tip: paste a screenshot straight from the clipboard — Ctrl+V';

	/// en: 'Reveal file in explorer'
	String get galleryReveal => 'Reveal file in explorer';

	/// en: 'Failed to reveal the folder in the explorer'
	String get galleryRevealFailed => 'Failed to reveal the folder in the explorer';

	/// en: 'Screenshot added to the gallery!'
	String get galleryScreenshotAdded => 'Screenshot added to the gallery!';

	/// en: 'Set as title cover'
	String get gallerySetCover => 'Set as title cover';

	/// en: 'Cover updated'
	String get gallerySetCoverDone => 'Cover updated';

	/// en: 'Failed to set the cover'
	String get gallerySetCoverFailed => 'Failed to set the cover';

	/// en: 'Upload image'
	String get galleryUpload => 'Upload image';

	/// en: 'Failed to add the screenshot'
	String get galleryUploadFailed => 'Failed to add the screenshot';

	/// en: 'Processing screenshot…'
	String get galleryUploading => 'Processing screenshot…';

	/// en: 'Link copied'
	String get galleryUrlCopied => 'Link copied';

	/// en: 'Open in full size'
	String get galleryViewFull => 'Open in full size';

	/// en: 'Genres'
	String get genresLabel => 'Genres';

	/// Overflow chip showing how many additional genres are hidden ({count})
	///
	/// en: '+ {count: num} more'
	String genresMore({required num count}) => '+ ${count} more';

	/// en: 'Adaptations & Manga'
	String get groupAdaptations => 'Adaptations & Manga';

	/// en: 'Main Story (Sequels & Prequels)'
	String get groupMain => 'Main Story (Sequels & Prequels)';

	/// en: 'Recaps & Others'
	String get groupOthers => 'Recaps & Others';

	/// en: 'Spin-offs & Side Stories'
	String get groupSpinoffs => 'Spin-offs & Side Stories';

	/// en: 'Hide supporting'
	String get hideSupporting => 'Hide supporting';

	/// en: 'Your history'
	String get historyTitle => 'Your history';

	/// en: 'Time played'
	String get hoursLabel => 'Time played';

	late final Translations$detail$gameAchievements$en gameAchievements = Translations$detail$gameAchievements$en.internal(_root);

	/// en: 'Large view'
	String get largeViewTooltip => 'Large view';

	/// en: 'Add'
	String get linkedSourcesAdd => 'Add';

	/// en: 'Source linked'
	String get linkedSourcesAdded => 'Source linked';

	/// en: 'Bind MangaLib, AniList or another source to keep all records of the title in one place.'
	String get linkedSourcesEmpty => 'Bind MangaLib, AniList or another source to keep all records of the title in one place.';

	/// Chip showing how many metadata fields were pulled from a linked source ({count})
	///
	/// en: '(one) {{count: num} field} (other) {{count: num} fields} (zero) {0 fields}'
	String linkedSourcesFieldsCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} field',
		other: '${count} fields',
		zero: '0 fields',
	);

	/// en: 'ID or link'
	String get linkedSourcesIdLabel => 'ID or link';

	/// en: 'Kinopoisk'
	String get linkedSourcesKinopoisk => 'Kinopoisk';

	/// en: 'Link'
	String get linkedSourcesLink => 'Link';

	/// en: 'Failed to load sources'
	String get linkedSourcesLoadError => 'Failed to load sources';

	/// en: 'Make primary'
	String get linkedSourcesMakePrimary => 'Make primary';

	/// en: 'Open on site'
	String get linkedSourcesOpen => 'Open on site';

	/// en: 'Primary source'
	String get linkedSourcesPrimarySource => 'Primary source';

	/// Button to rebind a linked external source to another entry
	///
	/// en: 'Change'
	String get linkedSourcesRelink => 'Change';

	/// Button to unlink an external source from this title
	///
	/// en: 'Remove'
	String get linkedSourcesRemove => 'Remove';

	/// en: 'Source'
	String get linkedSourcesSourceLabel => 'Source';

	/// en: 'Data taken:'
	String get linkedSourcesTakenLabel => 'Data taken:';

	/// en: 'External sources'
	String get linkedSourcesTitle => 'External sources';

	/// en: 'Sources updated'
	String get linkedSourcesUpdated => 'Sources updated';

	Map<String, String> get bookFormats => {
		'light_novel': 'Light Novel',
		'web_novel': 'Web Novel',
		'graphic_novel': 'Graphic Novel',
		'comics': 'Comics',
		'ebook': 'E-book',
		'audiobook': 'Audiobook',
		'hardcover': 'Hardcover',
		'paperback': 'Paperback',
	};
	late final Translations$detail$mangaFormats$en mangaFormats = Translations$detail$mangaFormats$en.internal(_root);

	/// en: 'Add to favorites'
	String get markFavorite => 'Add to favorites';

	/// en: 'Mark as read'
	String get markRead => 'Mark as read';

	/// en: 'Mark season watched'
	String get markSeasonWatched => 'Mark season watched';

	/// en: 'Mark volume completed'
	String get markVolumeComplete => 'Mark volume completed';

	/// en: 'Mark as watched'
	String get markWatched => 'Mark as watched';

	/// en: 'Empty fields updated, your edits kept.'
	String get metadataMergeKept => 'Empty fields updated, your edits kept.';

	/// en: 'Metadata updated successfully.'
	String get metadataUpdated => 'Metadata updated successfully.';

	/// en: 'min / ep'
	String get minPerEp => 'min / ep';

	/// en: 'min'
	String get minShort => 'min';

	/// Formatted episode runtime ({minutes})
	///
	/// en: '{minutes: num} min / ep'
	String minutesPerEpisodeValue({required num minutes}) => '${minutes} min / ep';

	/// en: 'No recommendations found.'
	String get noRecommendations => 'No recommendations found.';

	/// en: 'No description available.'
	String get noSynopsis => 'No description available.';

	/// en: 'Title not found.'
	String get notFound => 'Title not found.';

	/// en: 'Personal thoughts, impressions and review draft.'
	String get notesHint => 'Personal thoughts, impressions and review draft.';

	/// en: 'You don't have personal notes for this title yet. Click to save your impressions or a draft review...'
	String get notesPlaceholder => 'You don\'t have personal notes for this title yet. Click to save your impressions or a draft review...';

	/// en: 'Notes saved.'
	String get notesSaved => 'Notes saved.';

	/// en: 'Notes'
	String get notesShort => 'Notes';

	/// en: 'Expand notes'
	String get restoreNotes => 'Expand notes';

	/// en: 'Expand quotes'
	String get restoreQuotes => 'Expand quotes';

	/// en: 'Resize quotes and notes'
	String get resizeQuotesNotes => 'Resize quotes and notes';

	/// en: 'Language'
	String get originalLanguage => 'Language';

	/// en: 'Original title'
	String get originalTitle => 'Original title';

	/// en: 'Overview'
	String get overviewBadge => 'Overview';

	/// Cancel button in Overwrite Confirm modal
	///
	/// en: 'Cancel'
	String get overwriteCancel => 'Cancel';

	/// en: 'Overwrite everything from the source'
	String get overwriteFull => 'Overwrite everything from the source';

	/// en: 'What should happen to the fields you edited by hand?'
	String get overwriteHint => 'What should happen to the fields you edited by hand?';

	/// en: 'Update only empty (keep my edits)'
	String get overwriteSafe => 'Update only empty (keep my edits)';

	/// en: 'Your manual edits were detected'
	String get overwriteTitle => 'Your manual edits were detected';

	/// en: 'Pages'
	String get pagesLabel => 'Pages';

	/// en: 'Not selected'
	String get platformNotSelected => 'Not selected';

	/// en: 'Played on'
	String get playLocationLabel => 'Played on';

	/// en: 'Choose or type'
	String get playLocationPlaceholder => 'Choose or type';

	/// en: 'Pirated copy'
	String get playLocationPiratedCopy => 'Pirated copy';

	late final Translations$detail$previewModal$en previewModal = Translations$detail$previewModal$en.internal(_root);

	/// en: 'Progress'
	String get progressShort => 'Progress';

	/// en: 'Your progress'
	String get progressTitle => 'Your progress';

	/// en: 'Progress is not tracked for this type.'
	String get progressUnsupported => 'Progress is not tracked for this type.';

	/// Label for the selected external provider in source details
	///
	/// en: 'Provider'
	String get providerLabel => 'Provider';

	/// en: 'Quick facts'
	String get quickFacts => 'Quick facts';

	/// en: 'Add quote'
	String get quotesAdd => 'Add quote';

	/// en: 'Cancel'
	String get quotesCancel => 'Cancel';

	/// en: 'Page or chapter (e.g. p. 84)'
	String get quotesContextPlaceholder => 'Page or chapter (e.g. p. 84)';

	/// Delete button on a quote item
	///
	/// en: 'Delete'
	String get quotesDelete => 'Delete';

	/// Confirm button in quote delete dialog
	///
	/// en: 'Delete'
	String get quotesDeleteConfirmBtn => 'Delete';

	/// en: 'You have no saved quotes yet. Click + to save your favorite excerpt.'
	String get quotesEmpty => 'You have no saved quotes yet. Click + to save your favorite excerpt.';

	/// en: 'Enter a quote or memorable excerpt...'
	String get quotesPlaceholder => 'Enter a quote or memorable excerpt...';

	/// en: 'Save quote'
	String get quotesSave => 'Save quote';

	/// en: 'Quotes'
	String get quotesShort => 'Quotes';

	/// en: 'Quotes & highlights'
	String get quotesTitle => 'Quotes & highlights';

	/// Button opening the rating popover on the detail sidebar
	///
	/// en: 'Rate'
	String get rateButton => 'Rate';

	/// Formatted 10-point rating display ({score})
	///
	/// en: '{score: num} / 10'
	String ratingValue({required num score}) => '${score} / 10';

	/// en: 'Read more'
	String get readMore => 'Read more';

	/// en: 'Reading format'
	String get readingFormatLabel => 'Reading format';

	/// Preset reading format chips shown in the detail sidebar
	List<String> get readingFormatPresets => [
		'E-book',
		'Print',
		'Audiobook',
	];

	/// en: 'This title does not belong to a franchise.'
	String get relatedEmpty => 'This title does not belong to a franchise.';

	/// en: 'Title'
	String get relatedMissingTitle => 'Title';

	/// en: 'Unknown'
	String get relatedUnknownTitle => 'Unknown';

	late final Translations$detail$relatedPreview$en relatedPreview = Translations$detail$relatedPreview$en.internal(_root);

	/// en: 'Related franchise entries, sequels, spin-offs and adaptations'
	String get relatedSubtitle => 'Related franchise entries, sequels, spin-offs and adaptations';

	/// en: 'Related titles'
	String get relatedTitle => 'Related titles';

	late final Translations$detail$relations$en relations = Translations$detail$relations$en.internal(_root);

	/// en: 'Release date'
	String get releaseDateLabel => 'Release date';

	late final Translations$detail$releaseStatuses$en releaseStatuses = Translations$detail$releaseStatuses$en.internal(_root);

	/// en: 'Reset season'
	String get resetSeason => 'Reset season';

	/// en: 'Main'
	String get roleMain => 'Main';

	/// en: 'Supporting'
	String get roleSupporting => 'Supporting';

	/// en: 'Romaji title'
	String get romajiTitle => 'Romaji title';

	/// en: 'Criteria only'
	String get saveCriteriaOnly => 'Criteria only';

	/// Submit button showing the calculated average score ({score})
	///
	/// en: 'Save ({score: num} ★)'
	String saveDetailedScore({required num score}) => 'Save (${score} ★)';

	/// en: 'Save notes'
	String get saveNotes => 'Save notes';

	/// Toggle label to display the original untranslated synopsis
	///
	/// en: 'Original'
	String get showOriginal => 'Original';

	/// en: 'Show supporting'
	String get showSupporting => 'Show supporting';

	/// en: 'From start'
	String get sortAsc => 'From start';

	/// en: 'From end'
	String get sortDesc => 'From end';

	/// Metadata row label for the primary external data provider
	///
	/// en: 'Data source'
	String get source => 'Data source';

	/// Accessibility label for rating star button {score}
	///
	/// en: 'Rate {score: num}'
	String starAria({required num score}) => 'Rate ${score}';

	/// en: 'Start date'
	String get startDateLabel => 'Start date';

	/// en: 'Started'
	String get startedLabel => 'Started';

	/// en: 'Announced'
	String get statusAnnounced => 'Announced';

	/// en: 'Finished'
	String get statusFinished => 'Finished';

	/// en: 'Ongoing'
	String get statusOngoing => 'Ongoing';

	/// Status row or toast showing {status}
	///
	/// en: 'Status: {status: String}'
	String statusWithValue({required String status}) => 'Status: ${status}';

	/// en: 'Synopsis'
	String get synopsisTitle => 'Synopsis';

	/// en: 'Episodes'
	String get tabEpisodes => 'Episodes';

	/// en: 'Gallery'
	String get tabGallery => 'Gallery';

	/// en: 'Overview'
	String get tabOverview => 'Overview';

	/// en: 'Recommendations'
	String get tabRecommendations => 'Recommendations';

	/// en: 'Related'
	String get tabRelatedMedia => 'Related';

	/// en: 'Volumes'
	String get tabVolumes => 'Volumes';

	/// en: 'Tags'
	String get tagsLabel => 'Tags';

	/// en: 'Trailer not found'
	String get trailerNotFound => 'Trailer not found';

	/// en: 'This video has an age restriction'
	String get trailerAgeRestriction => 'This video has an age restriction';

	/// en: 'Could not load the trailer'
	String get trailerPlaybackFailed => 'Could not load the trailer';

	/// en: 'Open in browser'
	String get trailerOpenBrowser => 'Open in browser';

	/// en: 'Trailer'
	String get trailerTitle => 'Trailer';

	/// Button to translate the synopsis into the UI language
	///
	/// en: 'Translate'
	String get translate => 'Translate';

	/// en: 'Translating…'
	String get translating => 'Translating…';

	/// en: 'Remove from favorites'
	String get unmarkFavorite => 'Remove from favorites';

	/// Button to unmark a book/manga as completed
	///
	/// en: 'Unmark'
	String get unmarkRead => 'Unmark';

	/// Button to unmark a movie/show as watched
	///
	/// en: 'Unmark watched'
	String get unwatchAction => 'Unmark watched';

	/// en: 'Update metadata'
	String get updateMetadata => 'Update metadata';

	/// en: 'Updating…'
	String get updatingMetadata => 'Updating…';

	/// en: 'Your score'
	String get userScoreLabel => 'Your score';

	/// en: 'Grid'
	String get viewGrid => 'Grid';

	/// en: 'Grouped'
	String get viewGrouped => 'Grouped';

	/// en: 'Timeline'
	String get viewTimeline => 'Timeline';

	/// en: 'Voice Cast'
	String get voiceActorsTitle => 'Voice Cast';

	/// en: 'Voice studio'
	String get voiceStudioLabel => 'Voice studio';

	/// Preset voice/dub studio suggestions for anime titles
	List<String> get voiceStudioPresetsAnime => [
		'AniLibria',
		'Studio Band',
		'AniDUB',
		'Original',
		'Subtitles',
		'HDRezka',
	];

	/// Preset voice/dub studio suggestions for live-action TV shows
	List<String> get voiceStudioPresetsOther => [
		'Netflix',
		'Kinopoisk',
		'HDRezka',
		'LostFilm',
		'Original',
		'Subtitles',
		'Amazon Prime Video',
	];

	/// en: 'Current volume'
	String get volumeLabel => 'Current volume';

	/// en: 'Volume progress'
	String get volumeProgress => 'Volume progress';

	/// en: 'Volumes'
	String get volumesLabel => 'Volumes';

	/// Volumes summary badge in external detail preview ({count})
	///
	/// en: 'Volumes: {count: num}'
	String volumesWithCount({required num count}) => 'Volumes: ${count}';

	/// Number of user votes backing an external rating ({count})
	///
	/// en: 'Votes: {count: num}'
	String votes({required num count}) => 'Votes: ${count}';

	/// en: 'Mark as watched'
	String get watchAction => 'Mark as watched';

	/// en: 'Watched on'
	String get watchedOnLabel => 'Watched on';

	/// en: 'Pick or type'
	String get watchedOnPlaceholder => 'Pick or type';

	/// en: 'Your notes and thoughts'
	String get yourNotes => 'Your notes and thoughts';

	/// en: 'Your personal score'
	String get yourRating => 'Your personal score';

	/// Tooltip showing user score ({score})
	///
	/// en: 'Your personal score: {score: num}'
	String yourRatingWithScore({required num score}) => 'Your personal score: ${score}';
}

// Path: detailFlow
class Translations$detailFlow$en {
	Translations$detailFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Screenshot actions'
	String get galleryActions => 'Screenshot actions';

	/// en: 'Metadata refresh queued'
	String get metadataQueued => 'Metadata refresh queued';

	/// en: 'Could not reload the updated details'
	String get reloadFailed => 'Could not reload the updated details';
}

// Path: detailModal
class Translations$detailModal$en {
	Translations$detailModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Author'
	String get author => 'Author';

	/// en: '—'
	String get dateEmpty => '—';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Director'
	String get director => 'Director';

	/// en: 'Edit'
	String get edit => 'Edit';

	/// en: 'Finished at'
	String get finishedAt => 'Finished at';

	/// en: 'Network'
	String get network => 'Network';

	/// en: 'Platform'
	String get platform => 'Platform';

	/// en: 'Not rated'
	String get scoreEmpty => 'Not rated';

	/// en: 'Started at'
	String get startedAt => 'Started at';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'Type'
	String get typeLabel => 'Type';

	/// en: '—'
	String get valueEmpty => '—';
}

// Path: detailedScore
class Translations$detailedScore$en {
	Translations$detailedScore$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Gameplay'
	String get gameplay => 'Gameplay';

	/// en: 'Story & Lore'
	String get storyAndLore => 'Story & Lore';

	/// en: 'Visuals & Art'
	String get visualsAndArt => 'Visuals & Art';

	/// en: 'Sound & OST'
	String get musicAndSound => 'Sound & OST';

	/// en: 'Enjoyment'
	String get enjoyment => 'Enjoyment';

	/// en: 'Story'
	String get story => 'Story';

	/// en: 'Characters'
	String get characters => 'Characters';

	/// en: 'Writing Style'
	String get writingStyle => 'Writing Style';

	/// en: 'Pacing'
	String get pacing => 'Pacing';

	/// en: 'Impact'
	String get impact => 'Impact';

	/// en: 'Art'
	String get art => 'Art';

	/// en: 'Enjoyment'
	String get atmosphere => 'Enjoyment';

	/// en: 'Visuals'
	String get visuals => 'Visuals';

	/// en: 'Sound & OST'
	String get soundAndSoundtrack => 'Sound & OST';

	/// en: 'Clear {criterion: String}'
	String clearCriterion({required String criterion}) => 'Clear ${criterion}';
}

// Path: dropReason
class Translations$dropReason$en {
	Translations$dropReason$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Reason: '
	String get badgePrefix => 'Reason: ';

	/// en: 'Change reason'
	String get changeReason => 'Change reason';

	/// en: 'Remove reason'
	String get deleteReason => 'Remove reason';

	/// en: 'Why did you drop this?'
	String get modalTitle => 'Why did you drop this?';

	/// en: 'Short note (optional)...'
	String get notesPlaceholder => 'Short note (optional)...';

	/// en: 'Reason'
	String get reasonLabel => 'Reason';

	late final Translations$dropReason$reasons$en reasons = Translations$dropReason$reasons$en.internal(_root);

	/// en: 'Save'
	String get save => 'Save';

	/// en: 'Skip'
	String get skip => 'Skip';
}

// Path: editWorkspace
class Translations$editWorkspace$en {
	Translations$editWorkspace$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Reset layout'
	String get resetLayout => 'Reset layout';
}

// Path: editorFlow
class Translations$editorFlow$en {
	Translations$editorFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Tags'
	String get tags => 'Tags';

	/// en: 'Separate tags with commas or line breaks.'
	String get tagsHint => 'Separate tags with commas or line breaks.';

	/// en: 'Enter one tag per line. Commas are part of these tags.'
	String get tagsLines => 'Enter one tag per line. Commas are part of these tags.';
}

// Path: episodes
class Translations$episodes$en {
	Translations$episodes$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Cancel button when confirming episode progress reset
	///
	/// en: 'Cancel'
	String get cancelReset => 'Cancel';

	/// en: 'Really reset?'
	String get confirmReset => 'Really reset?';

	/// Episode list filter showing both watched and unwatched episodes
	///
	/// en: 'All'
	String get filterAll => 'All';

	/// en: 'Unwatched'
	String get filterUnwatched => 'Unwatched';

	/// en: 'Watched'
	String get filterWatched => 'Watched';

	/// Button to mark all episodes in a show as watched
	///
	/// en: 'All'
	String get markAll => 'All';

	/// en: 'Mark season'
	String get markSeason => 'Mark season';

	/// en: 'watch up to this'
	String get markUpTo => 'watch up to this';

	/// en: 'Next'
	String get nextBadge => 'Next';

	/// en: 'Episode list unavailable'
	String get noEpisodes => 'Episode list unavailable';

	/// Pace label before episodes-per-day badge
	///
	/// en: 'Pace:'
	String get paceLabelColon => 'Pace:';

	/// en: 'ep./day'
	String get perDay => 'ep./day';

	/// en: 'Reset all'
	String get resetAll => 'Reset all';

	/// Header above the seasons list showing total number of seasons ({n})
	///
	/// en: '(one) {Series · {n: num} season} (other) {Series · {n: num} seasons}'
	String seriesHeading({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Series · ${n} season',
		other: 'Series · ${n} seasons',
	);

	/// en: 'Newest first'
	String get sortNewFirst => 'Newest first';

	/// en: 'Oldest first'
	String get sortOldFirst => 'Oldest first';

	/// en: 'Episode sort order'
	String get sortTitle => 'Episode sort order';

	/// en: '^(?:Episode|Ep\\.?|Серия|Эпизод)\\s*\\d+\\s*[-–—:.]\\s*'
	String get titlePrefixPattern => '^(?:Episode|Ep\\.?|Серия|Эпизод)\\s*\\d+\\s*[-–—:.]\\s*';

	/// Total episode suffix next to watched counter ({total})
	///
	/// en: ' / {total: int} ep.'
	String totalEpProgress({required int total}) => '  / ${total} ep.';

	/// en: 'Clear season'
	String get unmarkSeason => 'Clear season';
}

// Path: errors
class Translations$errors$en {
	Translations$errors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Could not connect to the local Tsundoku server.'
	String get connectionError => 'Could not connect to the local Tsundoku server.';

	/// en: 'Connection to the server timed out.'
	String get connectionTimeout => 'Connection to the server timed out.';

	/// en: 'Insufficient token permissions'
	String get forbidden => 'Insufficient token permissions';

	/// en: 'The server took too long to respond. Try again or select fewer sites.'
	String get receiveTimeout => 'The server took too long to respond. Try again or select fewer sites.';

	/// en: 'The request was cancelled.'
	String get requestCancelled => 'The request was cancelled.';

	/// en: 'The request could not be completed.'
	String get requestFailed => 'The request could not be completed.';

	/// en: 'Update the connected Tsundoku server to use cover blur.'
	String get coverBlurUnavailable => 'Update the connected Tsundoku server to use cover blur.';

	/// en: 'Something went wrong. Please try again.'
	String get unexpected => 'Something went wrong. Please try again.';

	/// en: 'The file is not valid JSON or JSONC.'
	String get invalidJsonc => 'The file is not valid JSON or JSONC.';
}

// Path: franchise
class Translations$franchise$en {
	Translations$franchise$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Edit grouping'
	String get editGrouping => 'Edit grouping';

	/// en: 'Ungroup all'
	String get ungroup => 'Ungroup all';

	/// en: 'Ungroup all titles?'
	String get ungroupConfirm => 'Ungroup all titles?';

	/// en: 'The titles will return to the library with their progress, ratings, notes, and files.'
	String get ungroupHint => 'The titles will return to the library with their progress, ratings, notes, and files.';

	/// en: 'Could not load the franchise'
	String get loadingFailed => 'Could not load the franchise';

	/// en: 'Use as group cover'
	String get markPrimaryCover => 'Use as group cover';

	/// en: 'Primary'
	String get primaryCover => 'Primary';

	/// en: 'Expand all'
	String get expandAll => 'Expand all';

	/// en: 'Collapse all'
	String get collapseAll => 'Collapse all';

	/// en: 'All'
	String get allParts => 'All';

	/// en: 'Characteristics'
	String get characteristics => 'Characteristics';

	/// en: '(one) {{count: num} part} (other) {{count: num} parts}'
	String partCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} part',
		other: '${count} parts',
	);

	/// en: 'Group progress'
	String get progressTitle => 'Group progress';

	/// en: 'Units tracked'
	String get progressUnits => 'Units tracked';

	/// en: 'Titles'
	String get titles => 'Titles';

	/// en: 'Hours'
	String get hours => 'Hours';

	/// en: '{current: int} of {total: int} titles completed'
	String membersCompleted({required int current, required int total}) => '${current} of ${total} titles completed';

	/// en: 'Time spent'
	String get timeSpent => 'Time spent';

	/// en: 'Decrease progress for {title: String}'
	String decreaseProgress({required String title}) => 'Decrease progress for ${title}';

	/// en: 'Increase progress for {title: String}'
	String increaseProgress({required String title}) => 'Increase progress for ${title}';

	/// en: 'Started'
	String get startedAt => 'Started';

	/// en: 'Completed'
	String get completedAt => 'Completed';

	/// en: 'Release status'
	String get releaseStatus => 'Release status';

	/// en: 'Authors'
	String get authors => 'Authors';

	/// en: 'Staff'
	String get staff => 'Staff';

	/// en: 'Cast'
	String get cast => 'Cast';

	/// en: 'Authors and staff'
	String get people => 'Authors and staff';

	/// en: 'Ratings'
	String get ratings => 'Ratings';

	/// en: 'Group averages'
	String get averageRatings => 'Group averages';

	/// en: 'Ratings by title'
	String get memberRatings => 'Ratings by title';

	/// en: 'Average personal rating'
	String get userAverage => 'Average personal rating';

	/// en: 'Personal rating override'
	String get userOverride => 'Personal rating override';

	/// en: 'Add note'
	String get addNote => 'Add note';

	/// en: 'Edit note'
	String get editNote => 'Edit note';

	/// en: 'Delete this member’s note?'
	String get deleteNote => 'Delete this member’s note?';

	/// en: 'Edit quote'
	String get editQuote => 'Edit quote';

	/// en: 'Delete this member’s quote?'
	String get deleteQuote => 'Delete this member’s quote?';

	/// en: 'Choose a title'
	String get chooseMember => 'Choose a title';

	/// en: 'Add to franchise'
	String get addRecommendation => 'Add to franchise';

	/// en: 'Stop suggesting this title'
	String get blacklistRecommendation => 'Stop suggesting this title';

	/// en: 'No member images yet'
	String get noGallery => 'No member images yet';

	/// en: 'No member files yet'
	String get noFiles => 'No member files yet';
}

// Path: franchiseDialog
class Translations$franchiseDialog$en {
	Translations$franchiseDialog$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Group library items'
	String get manualTitle => 'Group library items';

	/// en: 'Edit grouping'
	String get editTitle => 'Edit grouping';

	/// en: 'New group'
	String get newGroup => 'New group';

	/// en: 'Existing group'
	String get existingGroup => 'Existing group';

	/// en: 'Group title'
	String get groupTitle => 'Group title';

	/// en: 'Search library titles'
	String get searchItems => 'Search library titles';

	/// en: 'Search groups'
	String get searchGroups => 'Search groups';

	/// en: 'Recommended matches'
	String get recommendedMatches => 'Recommended matches';

	/// en: 'All titles'
	String get allTitles => 'All titles';

	/// en: 'No matching ungrouped titles.'
	String get noItems => 'No matching ungrouped titles.';

	/// en: 'No matching groups.'
	String get noGroups => 'No matching groups.';

	/// en: 'Create group'
	String get createGroup => 'Create group';

	/// en: 'Create group ({count: int})'
	String createGroupWithCount({required int count}) => 'Create group (${count})';

	/// en: 'Add to group'
	String get addToGroup => 'Add to group';

	/// en: 'Add members'
	String get addMembers => 'Add members';

	/// en: 'Remove from group'
	String get removeMember => 'Remove from group';

	/// en: 'Drag to reorder'
	String get reorderMember => 'Drag to reorder';

	/// en: 'Fewer than two titles would remain. Ungroup to return all titles to the library.'
	String get fewMembers => 'Fewer than two titles would remain. Ungroup to return all titles to the library.';

	/// en: 'Ungroup'
	String get ungroup => 'Ungroup';
}

// Path: franchiseNavigation
class Translations$franchiseNavigation$en {
	Translations$franchiseNavigation$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Franchise group'
	String get groupTitle => 'Franchise group';

	/// en: '(one) {{count: num} member} (other) {{count: num} members}'
	String memberCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} member',
		other: '${count} members',
	);

	/// en: 'In the “{title}” group'
	String inGroup({required Object title}) => 'In the “${title}” group';

	/// en: 'Part of the “{title}” group'
	String partOfGroup({required Object title}) => 'Part of the “${title}” group';

	/// en: 'Group titles…'
	String get manualGrouping => 'Group titles…';

	/// en: 'Library'
	String get libraryResults => 'Library';

	/// en: 'Last activity'
	String get activityDate => 'Last activity';
}

// Path: genres
class Translations$genres$en {
	Translations$genres$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	Map<String, String> get genres => {
		'action': 'Action',
		'adventure': 'Adventure',
		'animals': 'Animals',
		'animation': 'Animation',
		'anime': 'Anime',
		'arcade': 'Arcade',
		'art_and_design': 'Art & Design',
		'biography': 'Biography',
		'board_and_card': 'Board & Card',
		'book': 'Book',
		'boys_love': 'Boys\' Love',
		'business_economics': 'Business & Economics',
		'casual': 'Casual',
		'classic': 'Classic',
		'comedy': 'Comedy',
		'comics': 'Comics',
		'crime': 'Crime',
		'cyberpunk': 'Cyberpunk',
		'dark_fantasy': 'Dark Fantasy',
		'demons': 'Demons',
		'detective': 'Detective',
		'documentary': 'Documentary',
		'donghua': 'Donghua',
		'doujinshi': 'Doujinshi',
		'drama': 'Drama',
		'early_access': 'Early Access',
		'ecchi': 'Ecchi',
		'education': 'Education',
		'erotica': 'Erotica',
		'fairy_tale': 'Fairy Tale',
		'family': 'Family',
		'fantasy': 'Fantasy',
		'fighting': 'Fighting',
		'film_noir': 'Film Noir',
		'folklore': 'Folklore',
		'free_to_play': 'Free to Play',
		'game_show': 'Game Show',
		'gender_bender': 'Gender Bender',
		'girls_love': 'Girls\' Love',
		'gore': 'Gore',
		'gourmet': 'Gourmet',
		'graphic_novel': 'Graphic Novel',
		'gun_fu': 'Gun Fu',
		'harem': 'Harem',
		'hentai': 'Hentai',
		'historical': 'Historical',
		'horror': 'Horror',
		'indie': 'Indie',
		'isekai': 'Isekai',
		'josei': 'Josei',
		'kids': 'Kids',
		'light_novel': 'Light Novel',
		'mahou_shoujo': 'Mahou Shoujo',
		'manga': 'Manga',
		'manhua': 'Manhua',
		'manhwa': 'Manhwa',
		'martial_arts': 'Martial Arts',
		'mecha': 'Mecha',
		'medical': 'Medical',
		'military': 'Military',
		'mmo': 'MMO',
		'music': 'Music',
		'mystery': 'Mystery',
		'news': 'News',
		'one_shot': 'One-shot',
		'parody': 'Parody',
		'philosophical': 'Philosophical',
		'platformer': 'Platformer',
		'poetry': 'Poetry',
		'political': 'Political',
		'post_apocalypse': 'Post-Apocalyptic',
		'programming_it': 'Programming & IT',
		'psychological': 'Psychological',
		'puzzle': 'Puzzle',
		'racing': 'Racing',
		'reality_tv': 'Reality TV',
		'religion': 'Religion',
		'roguelike': 'Roguelike',
		'romance': 'Romance',
		'rpg': 'RPG',
		'sandbox': 'Sandbox',
		'school': 'School',
		'sci_fi': 'Sci-Fi',
		'science': 'Science',
		'seinen': 'Seinen',
		'self_help': 'Self-Help',
		'shooter': 'Shooter',
		'short': 'Short',
		'shoujo': 'Shoujo',
		'shounen': 'Shounen',
		'simulation': 'Simulation',
		'slice_of_life': 'Slice of Life',
		'space': 'Space',
		'space_opera': 'Space Opera',
		'sports': 'Sports',
		'steampunk': 'Steampunk',
		'strategy': 'Strategy',
		'superhero': 'Superhero',
		'supernatural': 'Supernatural',
		'survival': 'Survival',
		'talk_show': 'Talk Show',
		'thriller': 'Thriller',
		'time_travel': 'Time Travel',
		'tv_movie': 'TV Movie',
		'urban_fantasy': 'Urban Fantasy',
		'utilities_software': 'Utilities & Software',
		'vampire': 'Vampire',
		'visual_novel': 'Visual Novel',
		'war': 'War',
		'web_comic': 'Web Comic',
		'webtoon': 'Webtoon',
		'western': 'Western',
		'work_life': 'Work Life',
		'zombies': 'Zombies',
	};
}

// Path: goalCycles
class Translations$goalCycles$en {
	Translations$goalCycles$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'What counts toward this goal'
	String get metric => 'What counts toward this goal';

	/// en: 'Currently completed titles'
	String get current => 'Currently completed titles';

	/// en: 'Distinct titles finished in the goal year'
	String get unique => 'Distinct titles finished in the goal year';

	/// en: 'All completions, including repeats'
	String get all => 'All completions, including repeats';

	/// en: 'Only recorded completion dates in the goal year count. Release years are optional.'
	String get dated => 'Only recorded completion dates in the goal year count. Release years are optional.';

	/// en: 'Update the server to use repeat-aware goals.'
	String get unsupported => 'Update the server to use repeat-aware goals.';

	/// en: 'Could not preview this goal. No changes were saved.'
	String get previewFailed => 'Could not preview this goal. No changes were saved.';

	/// Preview for a new goal in {year} with {count} qualifying completions
	///
	/// en: 'Progress for {year: num} would start at {count: num}. Create this goal?'
	String credit({required num year, required num count}) => 'Progress for ${year} would start at ${count}. Create this goal?';

	/// Compare {previous} and {count} toward the revised goal for {year}
	///
	/// en: 'Current progress is {previous: num}. With these rules, progress for {year: num} would be {count: num}. Save the changes?'
	String compare({required num previous, required num year, required num count}) => 'Current progress is ${previous}. With these rules, progress for ${year} would be ${count}. Save the changes?';
}

// Path: goals
class Translations$goals$en {
	Translations$goals$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Completed'
	String get completedBadge => 'Completed';

	/// Confirm button when deleting a goal
	///
	/// en: 'Delete'
	String get confirmDeleteBtn => 'Delete';

	/// en: 'New goal'
	String get createGoal => 'New goal';

	/// Confirmation prompt before deleting goal {title}
	///
	/// en: 'Delete goal "{title: String}"?'
	String deleteConfirm({required String title}) => 'Delete goal "${title}"?';

	/// en: 'Delete goal'
	String get deleteGoal => 'Delete goal';

	/// en: 'Goal deleted'
	String get deleted => 'Goal deleted';

	/// en: 'No goals for this year yet — create the first one!'
	String get empty => 'No goals for this year yet — create the first one!';

	/// en: 'Finish titles — progress updates automatically'
	String get finishHint => 'Finish titles — progress updates automatically';

	/// en: 'Failed to load goals'
	String get loadFailed => 'Failed to load goals';

	late final Translations$goals$modal$en modal = Translations$goals$modal$en.internal(_root);

	/// en: 'No titles count toward this goal yet'
	String get noMatches => 'No titles count toward this goal yet';

	/// en: 'Overall progress'
	String get overallProgress => 'Overall progress';

	/// Aggregated progress across all goals: {current} of {target} steps ({percent}%)
	///
	/// en: 'Total steps: {current: num} of {target: num} ({percent: num}%)'
	String stepsSummary({required num current, required num target, required num percent}) => 'Total steps: ${current} of ${target} (${percent}%)';

	/// Header summary showing {done} completed out of {total} goals
	///
	/// en: '(one) {{done: num} of {total: num} goal completed} (other) {{done: num} of {total: num} goals completed} (zero) {{done: num} of {total: num} goals completed}'
	String summaryOf({required num total, required num done}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total,
		one: '${done} of ${total} goal completed',
		other: '${done} of ${total} goals completed',
		zero: '${done} of ${total} goals completed',
	);

	/// en: 'Year'
	String get yearLabel => 'Year';
}

// Path: goalsFlow
class Translations$goalsFlow$en {
	Translations$goalsFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Choose a year'
	String get chooseYear => 'Choose a year';

	/// en: 'Enter a year from 1900 to 2200.'
	String get invalidYear => 'Enter a year from 1900 to 2200.';

	/// en: 'Enter a target from 1 to 100,000.'
	String get invalidTarget => 'Enter a target from 1 to 100,000.';

	/// en: 'Edit goal'
	String get edit => 'Edit goal';

	/// en: 'Could not save your changes.'
	String get failed => 'Could not save your changes.';

	/// en: 'This server does not support editing goals. Update the server and try again.'
	String get unsupported => 'This server does not support editing goals. Update the server and try again.';

	/// en: 'Goal not found. Refresh the goals list.'
	String get missing => 'Goal not found. Refresh the goals list.';

	/// en: 'Release year from'
	String get from => 'Release year from';

	/// en: 'Release year to'
	String get to => 'Release year to';

	/// en: 'The goal year counts titles completed that year. Release years are optional.'
	String get conditions => 'The goal year counts titles completed that year. Release years are optional.';

	/// en: 'Other filters will be preserved.'
	String get extra => 'Other filters will be preserved.';

	/// en: 'Enter release years between 1 and 9999, earliest first.'
	String get range => 'Enter release years between 1 and 9999, earliest first.';
}

// Path: gridFlow
class Translations$gridFlow$en {
	Translations$gridFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Your library is empty'
	String get emptyLibrary => 'Your library is empty';

	/// en: 'Search for a title'
	String get findTitle => 'Search for a title';

	/// en: 'Import titles'
	String get importTitles => 'Import titles';

	/// en: 'Clear filters'
	String get clearFilters => 'Clear filters';

	/// en: 'Time per chapter unknown'
	String get chapterPaceUnknown => 'Time per chapter unknown';

	/// en: 'Titles without a chapter time estimate — {count: int}'
	String unknownCount({required int count}) => 'Titles without a chapter time estimate — ${count}';
}

// Path: grouping
class Translations$grouping$en {
	Translations$grouping$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Grouping selector option meaning no grouping is applied
	///
	/// en: 'All'
	String get all => 'All';

	/// en: 'By franchise'
	String get byFranchise => 'By franchise';

	/// en: 'By status'
	String get byStatus => 'By status';

	/// en: 'Grouping'
	String get label => 'Grouping';

	/// en: 'No franchise'
	String get noFranchise => 'No franchise';
}

// Path: header
class Translations$header$en {
	Translations$header$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add media'
	String get addButton => 'Add media';

	/// en: 'Personal tracker for games, movies, books and TV shows'
	String get description => 'Personal tracker for games, movies, books and TV shows';

	/// Tooltip for the power/exit button in the top app bar
	///
	/// en: 'Exit / Power'
	String get exit => 'Exit / Power';

	/// en: 'Interface language'
	String get language => 'Interface language';

	/// en: 'Offline'
	String get offlineBadgeText => 'Offline';

	/// en: 'Offline mode active: external networks blocked, search runs only on local databases'
	String get offlineBadgeTooltip => 'Offline mode active: external networks blocked, search runs only on local databases';

	/// en: 'Search titles'
	String get searchButton => 'Search titles';

	/// en: 'Search titles — Ctrl+K'
	String get searchTooltip => 'Search titles — Ctrl+K';

	/// en: 'Updating data...'
	String get updatingData => 'Updating data...';
}

// Path: holdToDelete
class Translations$holdToDelete$en {
	Translations$holdToDelete$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Deleting…'
	String get deleting => 'Deleting…';

	/// en: 'Hold for 1 sec'
	String get hint => 'Hold for 1 sec';
}

// Path: home
class Translations$home$en {
	Translations$home$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'All categories'
	String get allCategories => 'All categories';

	/// en: 'Categories'
	String get categories => 'Categories';

	/// en: 'By status'
	String get groupByStatus => 'By status';

	/// en: 'By media type'
	String get groupByType => 'By media type';

	/// en: 'No grouping'
	String get groupNone => 'No grouping';

	/// en: 'Grouping'
	String get grouping => 'Grouping';

	/// en: 'Show all (currently limited to 6 rows)'
	String get showAllRows => 'Show all (currently limited to 6 rows)';

	/// en: 'Limit to 6 rows'
	String get limitToSixRows => 'Limit to 6 rows';

	/// en: 'Nothing to pick from — adjust the filters'
	String get randomEmpty => 'Nothing to pick from — adjust the filters';

	/// en: 'Random title'
	String get randomPick => 'Random title';

	/// Toast announcing the randomly picked backlog title {title}
	///
	/// en: 'Selected: {title: String} 🎲'
	String randomPickToast({required String title}) => 'Selected: ${title} 🎲';

	/// en: 'Reset filters'
	String get resetFilters => 'Reset filters';

	/// en: 'Search home...'
	String get searchPlaceholder => 'Search home...';
}

// Path: iconFlow
class Translations$iconFlow$en {
	Translations$iconFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Desktop window icon'
	String get desktopIconTitle => 'Desktop window icon';

	/// en: 'Choose the Tsundoku window icon for Windows and Linux. The Android app icon stays the same.'
	String get desktopIconDescription => 'Choose the Tsundoku window icon for Windows and Linux. The Android app icon stays the same.';
}

// Path: importModal
class Translations$importModal$en {
	Translations$importModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add imported titles to a list'
	String get addToList => 'Add imported titles to a list';

	/// en: 'Upload JSON file'
	String get anilistFileTab => 'Upload JSON file';

	/// en: 'By profile username'
	String get anilistProfileTab => 'By profile username';

	/// en: 'AniList username'
	String get anilistUsername => 'AniList username';

	/// en: 'Enter an AniList username.'
	String get anilistUsernameError => 'Enter an AniList username.';

	/// en: 'e.g. Mai-kun'
	String get anilistUsernamePlaceholder => 'e.g. Mai-kun';

	/// en: 'Anime'
	String get animeLibSub => 'Anime';

	/// en: 'Create a custom 'Favorites' list for starred titles'
	String get anixartFavoritesCheckbox => 'Create a custom \'Favorites\' list for starred titles';

	/// en: 'Status for titles marked 'Not watching' (Favorites only)'
	String get anixartUnwatchingStatusLabel => 'Status for titles marked \'Not watching\' (Favorites only)';

	/// en: 'Browser bookmarklet button'
	String get bookmarkletButton => 'Browser bookmarklet button';

	/// en: '📥 Tsundoku Import (drag to bookmarks)'
	String get bookmarkletButtonText => '📥 Tsundoku Import (drag to bookmarks)';

	/// en: '📌 Drag this button to your browser bookmarks bar (Ctrl+Shift+B)!\n\nOr click 'Copy bookmarklet link' on the right to create the bookmark manually.'
	String get bookmarkletDragAlert => '📌 Drag this button to your browser bookmarks bar (Ctrl+Shift+B)!\n\nOr click \'Copy bookmarklet link\' on the right to create the bookmark manually.';

	/// en: '← drag and drop to your bookmarks bar'
	String get bookmarkletDragHint => '← drag and drop to your bookmarks bar';

	/// en: 'Click and drag to browser bookmarks bar (Ctrl+Shift+B)'
	String get bookmarkletDragTooltip => 'Click and drag to browser bookmarks bar (Ctrl+Shift+B)';

	/// en: 'Drag this button to your browser bookmarks bar'
	String get bookmarkletInstruction => 'Drag this button to your browser bookmarks bar';

	/// en: '. Then open any page on MangaLib, AnimeLib, or RanobeLib and just click the bookmark!'
	String get bookmarkletInstructionSuffix => '. Then open any page on MangaLib, AnimeLib, or RanobeLib and just click the bookmark!';

	/// en: 'Change file'
	String get changeFile => 'Change file';

	/// en: 'Check'
	String get checkProfile => 'Check';

	/// en: 'Choose a list.'
	String get chooseListError => 'Choose a list.';

	/// en: 'Clipboard is empty. Copy and run the script on any Lib website first, then click this button.'
	String get clipboardEmpty => 'Clipboard is empty. Copy and run the script on any Lib website first, then click this button.';

	/// en: 'Clipboard does not contain valid bookmark JSON. Make sure the collector script completed.'
	String get clipboardNoJson => 'Clipboard does not contain valid bookmark JSON. Make sure the collector script completed.';

	/// en: 'Clipboard is unavailable in your browser. Choose 'File' tab and upload your tsundoku-sociallib.json.'
	String get clipboardUnavailable => 'Clipboard is unavailable in your browser. Choose \'File\' tab and upload your tsundoku-sociallib.json.';

	/// Close button on the import modal/panel
	///
	/// en: 'Close'
	String get close => 'Close';

	/// en: 'Collect bookmarks via browser script (100% Cloudflare bypass)'
	String get collectViaScript => 'Collect bookmarks via browser script (100% Cloudflare bypass)';

	/// en: 'Completed'
	String get completed => 'Completed';

	/// en: 'Continue import'
	String get continueImport => 'Continue import';

	/// en: 'Failed to copy bookmarklet to clipboard'
	String get copyBookmarkletFailed => 'Failed to copy bookmarklet to clipboard';

	/// en: 'Copy bookmarklet link'
	String get copyBookmarkletLink => 'Copy bookmarklet link';

	/// en: 'Copy collector script'
	String get copyCollectorScript => 'Copy collector script';

	/// en: 'Failed to copy script to clipboard'
	String get copyScriptFailed => 'Failed to copy script to clipboard';

	/// en: 'Copy JSON example'
	String get copyTemplate => 'Copy JSON example';

	/// Title count badge next to a custom SocialLib folder ({count})
	///
	/// en: '(one) {{count: num} title} (other) {{count: num} titles} (zero) {0 titles}'
	String customFolderCountLabel({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} title',
		other: '${count} titles',
		zero: '0 titles',
	);

	/// en: 'Custom folder'
	String get customFolderDefaultName => 'Custom folder';

	/// en: 'Custom folders'
	String get customFolders => 'Custom folders';

	/// Checkbox label to create a list named {folder} for imported titles
	///
	/// en: 'Create «{folder: String}» list in Tsundoku and add these titles there'
	String customFoldersCreateListFor({required String folder}) => 'Create «${folder}» list in Tsundoku and add these titles there';

	/// en: 'Create matching lists in Tsundoku and add these titles there'
	String get customFoldersCreateLists => 'Create matching lists in Tsundoku and add these titles there';

	/// en: 'Found titles from custom SocialLib folders. Choose status and list options for each folder:'
	String get customFoldersExplanation => 'Found titles from custom SocialLib folders. Choose status and list options for each folder:';

	/// en: 'Library status'
	String get customFoldersStatusLabel => 'Library status';

	/// en: 'Custom Lists Setup'
	String get customFoldersTitle => 'Custom Lists Setup';

	/// en: 'Custom file'
	String get customTitle => 'Custom file';

	/// Default placeholder name for a new list imported from {provider}
	///
	/// en: '{provider: String} import'
	String defaultList({required String provider}) => '${provider} import';

	/// en: 'Transfer progress, ratings and lists from popular services or custom files.'
	String get description => 'Transfer progress, ratings and lists from popular services or custom files.';

	/// en: '💾 Download bookmarks copy (.json)'
	String get downloadBookmarksDump => '💾 Download bookmarks copy (.json)';

	/// en: 'Drop a file here or click to browse'
	String get dropFile => 'Drop a file here or click to browse';

	/// en: 'Dropped'
	String get dropped => 'Dropped';

	/// en: 'Dropped / Removed'
	String get droppedRemoved => 'Dropped / Removed';

	/// Summary line listing duplicate titles skipped during import ({titles})
	///
	/// en: 'Duplicates: {titles: String}'
	String duplicatesWithTitles({required String titles}) => 'Duplicates: ${titles}';

	/// en: 'Use an existing list'
	String get existingList => 'Use an existing list';

	/// en: 'The import failed.'
	String get failed => 'The import failed.';

	/// en: 'Favorites'
	String get favorites => 'Favorites';

	/// en: 'File .json / .csv'
	String get fileJsonCsv => 'File .json / .csv';

	/// en: 'File or profile'
	String get fileLabel => 'File or profile';

	/// en: 'File selected'
	String get fileSelected => 'File selected';

	/// Hint line listing accepted file extensions ({formats})
	///
	/// en: 'Supported formats: {formats: String}'
	String formats({required String formats}) => 'Supported formats: ${formats}';

	/// en: 'Enter your AniList profile username — lists will be loaded via the public API.'
	String get helpAnilist => 'Enter your AniList profile username — lists will be loaded via the public API.';

	/// en: 'Export bookmarks from the Anixart mobile app as a CSV file and upload it here.'
	String get helpAnixart => 'Export bookmarks from the Anixart mobile app as a CSV file and upload it here.';

	/// en: 'Import your own JSON or CSV with the columns: title, type, status, score, progress, totalCount, author / studio / director, releaseYear.'
	String get helpCustom => 'Import your own JSON or CSV with the columns: title, type, status, score, progress, totalCount, author / studio / director, releaseYear.';

	/// en: 'Goodreads: My Books → Import and Export → Export Library.'
	String get helpGoodreads => 'Goodreads: My Books → Import and Export → Export Library.';

	/// en: 'Letterboxd: Settings → Data → Export your data (diary.csv / watched.csv / ratings.csv).'
	String get helpLetterboxd => 'Letterboxd: Settings → Data → Export your data (diary.csv / watched.csv / ratings.csv).';

	/// en: 'MyAnimeList: Profile → Anime List / Manga List → Export. XML and JSON are supported.'
	String get helpMal => 'MyAnimeList: Profile → Anime List / Manga List → Export. XML and JSON are supported.';

	/// en: 'Fast import for the entire SocialLib ecosystem (MangaLib, AnimeLib, RanobeLib, SlashLib, HentaiLib)'
	String get helpMangalib => 'Fast import for the entire SocialLib ecosystem (MangaLib, AnimeLib, RanobeLib, SlashLib, HentaiLib)';

	/// en: 'Shikimori: export your list from your profile as XML or JSON.'
	String get helpShikimori => 'Shikimori: export your list from your profile as XML or JSON.';

	/// en: 'Your profile and games must be public. Get a Steam Web API key here.'
	String get helpSteam => 'Your profile and games must be public. Get a Steam Web API key here.';

	/// en: '18+'
	String get hentaiLibSub => '18+';

	/// en: 'Hide template example'
	String get hideTemplate => 'Hide template example';

	/// en: 'Import'
	String get import => 'Import';

	/// en: 'Import another'
	String get importAnother => 'Import another';

	/// en: 'Imported'
	String get imported => 'Imported';

	/// en: 'Importing…'
	String get importing => 'Importing…';

	/// en: 'Importing...'
	String get importingStatus => 'Importing...';

	/// en: 'Instant bookmark collector'
	String get instantCollector => 'Instant bookmark collector';

	/// en: 'Bypasses Cloudflare restrictions, instantly exporting bookmarks from all chosen Lib sites with progress, scores, and statuses.'
	String get instantCollectorDesc => 'Bypasses Cloudflare restrictions, instantly exporting bookmarks from all chosen Lib sites with progress, scores, and statuses.';

	/// en: '1-second bookmarks export directly from your browser'
	String get instantCollectorTitle => '1-second bookmarks export directly from your browser';

	/// en: 'This file format is not supported for this source.'
	String get invalidFile => 'This file format is not supported for this source.';

	/// en: 'Link copied!'
	String get linkCopied => 'Link copied!';

	/// en: 'Enter a name for the new list.'
	String get listNameError => 'Enter a name for the new list.';

	/// en: 'Lists to import'
	String get listsToImport => 'Lists to import';

	/// en: 'Manga'
	String get mangaLibSub => 'Manga';

	late final Translations$importModal$mangalibAuth$en mangalibAuth = Translations$importModal$mangalibAuth$en.internal(_root);

	/// en: 'Create a new list'
	String get newList => 'Create a new list';

	/// en: 'Name of the new list'
	String get newListName => 'Name of the new list';

	/// en: 'JSON file'
	String get jsonFile => 'JSON file';

	/// en: 'Open background jobs'
	String get openJobs => 'Open background jobs';

	/// en: 'On Hold / Waiting'
	String get onHoldWaiting => 'On Hold / Waiting';

	/// en: '1 click without F12'
	String get oneClickNoF12 => '1 click without F12';

	/// en: 'Open list'
	String get openList => 'Open list';

	/// en: '3. Import options'
	String get options => '3. Import options';

	/// en: 'Import options'
	String get optionsTitle => 'Import options';

	/// en: 'Paste from clipboard and import'
	String get pasteAndImport => 'Paste from clipboard and import';

	/// en: 'Paste bookmarks JSON'
	String get pasteBookmarks => 'Paste bookmarks JSON';

	/// en: 'Paste the contents of your SocialLib bookmarks export'
	String get pasteBookmarksHint => 'Paste the contents of your SocialLib bookmarks export';

	/// en: 'Plan to read'
	String get planned => 'Plan to read';

	/// en: 'SteamID64 or profile format looks valid.'
	String get profileValid => 'SteamID64 or profile format looks valid.';

	/// en: 'Light Novels / Books'
	String get ranobeLibSub => 'Light Novels / Books';

	/// en: 'Reading'
	String get reading => 'Reading';

	/// en: 'Reading / Watching'
	String get readingWatching => 'Reading / Watching';

	/// en: 'Recommended'
	String get recommended => 'Recommended';

	/// en: 'Save key to settings'
	String get saveSteamKey => 'Save key to settings';

	/// en: 'Script copied!'
	String get scriptCopied => 'Script copied!';

	/// en: 'Choose a file to import.'
	String get selectFileError => 'Choose a file to import.';

	/// en: 'Select a list…'
	String get selectList => 'Select a list…';

	/// Selection counter showing {selected} chosen out of {total} items
	///
	/// en: 'Selected: {selected: num} of {total: num}'
	String selectedOf({required num selected, required num total}) => 'Selected: ${selected} of ${total}';

	/// en: 'Show template example'
	String get showTemplate => 'Show template example';

	/// en: 'Skip titles already in my library'
	String get skipDuplicates => 'Skip titles already in my library';

	/// en: 'Duplicates skipped'
	String get skipped => 'Duplicates skipped';

	/// en: 'Need review'
	String get clarificationCard => 'Need review';

	/// en: 'Open card'
	String get openCard => 'Open card';

	/// en: 'Review'
	String get openClarify => 'Review';

	/// en: 'No titles in this category.'
	String get emptyCategoryList => 'No titles in this category.';

	/// en: 'already in library as «{title: String}» ({percent: num}%)'
	String alreadyInLibraryPercent({required String title, required num percent}) => 'already in library as «${title}» (${percent}%)';

	/// en: 'already in library as «{title: String}»'
	String alreadyInLibrarySimple({required String title}) => 'already in library as «${title}»';

	/// en: 'similar to «{title: String}» ({percent: num}%)'
	String similarToPercent({required String title, required num percent}) => 'similar to «${title}» (${percent}%)';

	/// en: 'Imported'
	String get badgeImported => 'Imported';

	/// en: 'Skipped'
	String get badgeSkipped => 'Skipped';

	/// en: 'Merged'
	String get badgeMerged => 'Merged';

	/// en: 'Needs review'
	String get badgeClarification => 'Needs review';

	/// Result banner line showing how many duplicate entries were skipped ({count})
	///
	/// en: '(one) {1 duplicate skipped} (other) {Duplicates skipped: {count: num}} (zero) {Duplicates skipped: 0}'
	String skippedDuplicatesWithCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '1 duplicate skipped',
		other: 'Duplicates skipped: ${count}',
		zero: 'Duplicates skipped: 0',
	);

	/// en: 'Slash'
	String get slashLibSub => 'Slash';

	/// en: 'Loading SocialLib bookmarks...'
	String get socialLibLoading => 'Loading SocialLib bookmarks...';

	/// en: 'SocialLib Ecosystem Sites'
	String get socialLibSites => 'SocialLib Ecosystem Sites';

	/// en: 'Choose a source'
	String get source => 'Choose a source';

	/// en: 'Source selection'
	String get sourceTitle => 'Source selection';

	/// en: 'Start import'
	String get start => 'Start import';

	/// en: 'Completed'
	String get statusCompleted => 'Completed';

	/// en: 'Dropped'
	String get statusDropped => 'Dropped';

	/// en: 'In Progress'
	String get statusInProgress => 'In Progress';

	/// en: 'On Hold'
	String get statusOnHold => 'On Hold';

	/// en: 'Planned'
	String get statusPlanned => 'Planned';

	/// en: 'Skip'
	String get statusSkip => 'Skip';

	/// en: 'A Steam Web API key is required to sync achievements'
	String get steamAchievementsNeedKey => 'A Steam Web API key is required to sync achievements';

	/// en: 'Steam Web API key (optional if configured on the server)'
	String get steamApiKey => 'Steam Web API key (optional if configured on the server)';

	/// en: 'Get Steam API key: steamcommunity.com/dev/apikey'
	String get steamApiKeyLinkLabel => 'Get Steam API key: steamcommunity.com/dev/apikey';

	/// en: 'JSON file'
	String get steamFileTab => 'JSON file';

	/// en: '✓ API key is configured on the server'
	String get steamKeyConfigured => '✓ API key is configured on the server';

	/// en: 'SteamID64 or public profile URL'
	String get steamProfile => 'SteamID64 or public profile URL';

	/// en: 'https://steamcommunity.com/id/... or 76561198...'
	String get steamProfilePlaceholder => 'https://steamcommunity.com/id/... or 76561198...';

	/// en: 'ID: {id: String}'
	String linkedAccountId({required String id}) => 'ID: ${id}';

	/// en: 'Public profile'
	String get steamProfileTab => 'Public profile';

	/// en: 'Enter a SteamID64 or profile URL.'
	String get steamRequired => 'Enter a SteamID64 or profile URL.';

	/// en: 'Skip games with less than 2 hours played'
	String get steamSkipShortSessions => 'Skip games with less than 2 hours played';

	/// en: 'Pull unlocked achievements from the Steam profile'
	String get steamSyncAchievements => 'Pull unlocked achievements from the Steam profile';

	/// en: 'Open your profile or bookmarks page on any Lib website'
	String get step1Text => 'Open your profile or bookmarks page on any Lib website';

	/// en: ', paste the script, and press'
	String get step2TextMid => ', paste the script, and press';

	/// en: '). The bookmarklet will instantly dump bookmarks.'
	String get step2TextPost => '). The bookmarklet will instantly dump bookmarks.';

	/// en: 'Click the bookmark in your browser (or open dev console with'
	String get step2TextPre => 'Click the bookmark in your browser (or open dev console with';

	/// en: '"Paste from clipboard and import"'
	String get step3TextBtn => '"Paste from clipboard and import"';

	/// en: 'below.'
	String get step3TextPost => 'below.';

	/// en: 'If direct upload was blocked by the browser, the data is already copied to clipboard: simply click'
	String get step3TextPre => 'If direct upload was blocked by the browser, the data is already copied to clipboard: simply click';

	/// en: 'User profile'
	String get subtitleAnilist => 'User profile';

	/// en: 'Anime CSV export'
	String get subtitleAnixart => 'Anime CSV export';

	/// en: 'Universal JSON / CSV'
	String get subtitleCustom => 'Universal JSON / CSV';

	/// en: 'MangaLib / AnimeLib / RanobeLib'
	String get subtitleMangalib => 'MangaLib / AnimeLib / RanobeLib';

	/// en: 'Games / Profile'
	String get subtitleSteam => 'Games / Profile';

	/// en: 'Import complete'
	String get success => 'Import complete';

	/// en: 'Supports tsundoku-sociallib.json files'
	String get supportsMangaLibFiles => 'Supports tsundoku-sociallib.json files';

	/// en: 'Example copied'
	String get templateCopied => 'Example copied';

	/// en: 'Failed to copy the example.'
	String get templateCopyFailed => 'Failed to copy the example.';

	/// en: 'CSV headers'
	String get templateCsvLabel => 'CSV headers';

	/// en: 'JSON example'
	String get templateJsonLabel => 'JSON example';

	/// en: 'Import your library'
	String get title => 'Import your library';

	/// en: 'Total found'
	String get total => 'Total found';

	late final Translations$importModal$preview$en preview = Translations$importModal$preview$en.internal(_root);
}

// Path: importsFlow
class Translations$importsFlow$en {
	Translations$importsFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Every selected film is marked as watched by default. Choose a diary, watched or ratings export. Watchlists are unsupported.'
	String get letterboxdWarning => 'Every selected film is marked as watched by default. Choose a diary, watched or ratings export. Watchlists are unsupported.';

	/// en: 'This looks like a watchlist. Choose diary.csv, watched.csv or ratings.csv instead.'
	String get letterboxdWatchlist => 'This looks like a watchlist. Choose diary.csv, watched.csv or ratings.csv instead.';

	/// en: 'Choose a Steam GetOwnedGames JSON file. The response.games or games array should contain appid and name for each game. playtime_forever is optional and uses minutes. For a prepared CSV, choose Custom file and include title and type columns with game as the type.'
	String get steamFile => 'Choose a Steam GetOwnedGames JSON file. The response.games or games array should contain appid and name for each game. playtime_forever is optional and uses minutes. For a prepared CSV, choose Custom file and include title and type columns with game as the type.';

	/// en: 'Choose the file format'
	String get fileFormat => 'Choose the file format';

	/// en: 'No titles found. Check the export format and choose another file.'
	String get emptyFile => 'No titles found. Check the export format and choose another file.';

	/// en: 'File records {total: int} · Accepted {accepted: int} · Rejected {rejected: int}'
	String summary({required int total, required int accepted, required int rejected}) => 'File records ${total} · Accepted ${accepted} · Rejected ${rejected}';

	/// en: 'File review'
	String get report => 'File review';

	/// en: 'CSV record {position: int} · {reason: String}'
	String csv({required int position, required String reason}) => 'CSV record ${position} · ${reason}';

	/// en: 'JSON index {position: int} · {reason: String}'
	String json({required int position, required String reason}) => 'JSON index ${position} · ${reason}';

	/// en: 'The first record after the header is 1. Blank lines are ignored.'
	String get csvHint => 'The first record after the header is 1. Blank lines are ignored.';

	/// en: 'The first array entry has index 0.'
	String get jsonHint => 'The first array entry has index 0.';

	/// en: 'Missing title'
	String get missingTitle => 'Missing title';

	/// en: 'Missing or unknown media type'
	String get unknownType => 'Missing or unknown media type';

	/// en: 'Expected a JSON object'
	String get invalidRecord => 'Expected a JSON object';

	/// en: 'Invalid record'
	String get invalidRow => 'Invalid record';

	/// en: 'Showing the first {count: int} rejected records.'
	String limited({required int count}) => 'Showing the first ${count} rejected records.';

	/// en: 'Choose a corrected file'
	String get retry => 'Choose a corrected file';

	/// en: 'Review accepted records'
	String get review => 'Review accepted records';
}

// Path: jobsFlow
class Translations$jobsFlow$en {
	Translations$jobsFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Removed from group'
	String get removed => 'Removed from group';

	/// en: 'Restore'
	String get restore => 'Restore';

	/// en: 'Will be added'
	String get additions => 'Will be added';

	/// en: 'Already in the group'
	String get existing => 'Already in the group';

	/// en: 'Requesting cancellation…'
	String get sending => 'Requesting cancellation…';

	/// en: 'Cancellation requested. Waiting for the result.'
	String get requested => 'Cancellation requested. Waiting for the result.';

	/// en: 'No response to the cancellation request.'
	String get noResponse => 'No response to the cancellation request.';

	/// en: 'The server could not find this job to cancel.'
	String get jobGone => 'The server could not find this job to cancel.';

	/// en: 'You do not have permission to cancel this job.'
	String get denied => 'You do not have permission to cancel this job.';

	/// en: 'Cancellation could not be confirmed (HTTP {status: int}).'
	String rejected({required int status}) => 'Cancellation could not be confirmed (HTTP ${status}).';

	/// en: 'Waiting for a job status update.'
	String get unverified => 'Waiting for a job status update.';

	/// en: 'Retry cancellation'
	String get retry => 'Retry cancellation';
}

// Path: library
class Translations$library$en {
	Translations$library$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Media library'
	String get collectionLabel => 'Media library';

	/// en: 'Try another filter or add your first title.'
	String get emptyHint => 'Try another filter or add your first title.';

	/// en: 'Nothing found'
	String get emptyTitle => 'Nothing found';

	/// en: 'Library filters'
	String get filtersLabel => 'Library filters';

	/// en: 'Search library'
	String get searchPlaceholder => 'Search library';

	/// Toolbar badge showing total matching library titles ({count})
	///
	/// en: 'Total: {count: num}'
	String resultCount({required num count}) => 'Total: ${count}';

	/// Toolbar badge showing {total} total titles and {shown} currently rendered
	///
	/// en: 'Total: {total: num} (showing {shown: num})'
	String resultCountWithShown({required num total, required num shown}) => 'Total: ${total} (showing ${shown})';
}

// Path: mediaDetailUi
class Translations$mediaDetailUi$en {
	Translations$mediaDetailUi$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	Map<String, String> get languageNames => {
		'en': 'English',
		'ja': 'Japanese',
		'ko': 'Korean',
		'zh': 'Chinese',
		'ru': 'Russian',
		'fr': 'French',
		'es': 'Spanish',
		'de': 'German',
		'it': 'Italian',
		'pt': 'Portuguese',
	};
	Map<String, String> get countryNames => {
		'US': 'United States',
		'JP': 'Japan',
		'KR': 'South Korea',
		'CN': 'China',
		'RU': 'Russia',
		'FR': 'France',
		'ES': 'Spain',
		'DE': 'Germany',
		'IT': 'Italy',
		'PT': 'Portugal',
		'GB': 'United Kingdom',
		'CA': 'Canada',
	};

	/// en: 'Sections'
	String get sections => 'Sections';

	/// en: 'E{episode: int}'
	String episodeNumber({required int episode}) => 'E${episode}';

	/// en: 'S{season: int}E{episode: int}'
	String seasonEpisodeNumber({required int season, required int episode}) => 'S${season}E${episode}';

	/// en: 'AniList'
	String get aniListName => 'AniList';

	/// en: '35160--slug'
	String get linkedSourceIdExample => '35160--slug';

	/// en: '{year: int}'
	String releaseYear({required int year}) => '${year}';

	/// en: 'Publication date'
	String get publicationDate => 'Publication date';

	/// en: 'Tags'
	String get tags => 'Tags';

	/// en: 'Coming Soon'
	String get gameComingSoon => 'Coming Soon';

	/// en: 'Early Access'
	String get gameEarlyAccess => 'Early Access';

	/// en: 'Full Release'
	String get gameFullRelease => 'Full Release';

	late final Translations$mediaDetailUi$bookEdition$en bookEdition = Translations$mediaDetailUi$bookEdition$en.internal(_root);
	late final Translations$mediaDetailUi$movieStatus$en movieStatus = Translations$mediaDetailUi$movieStatus$en.internal(_root);
	late final Translations$mediaDetailUi$relations$en relations = Translations$mediaDetailUi$relations$en.internal(_root);
	late final Translations$mediaDetailUi$relink$en relink = Translations$mediaDetailUi$relink$en.internal(_root);
	late final Translations$mediaDetailUi$fillMissing$en fillMissing = Translations$mediaDetailUi$fillMissing$en.internal(_root);
	late final Translations$mediaDetailUi$creator$en creator = Translations$mediaDetailUi$creator$en.internal(_root);

	/// en: 'voice'
	String get voice => 'voice';
}

// Path: navigation
class Translations$navigation$en {
	Translations$navigation$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Anime'
	String get anime => 'Anime';

	/// en: 'Tsundoku'
	String get appName => 'Tsundoku';

	/// en: 'Books'
	String get book => 'Books';

	/// en: 'Media tracker'
	String get brand => 'Media tracker';

	/// en: 'Calendar'
	String get calendar => 'Calendar';

	/// en: 'Add media'
	String get create => 'Add media';

	/// en: 'Games'
	String get game => 'Games';

	/// en: 'Goals'
	String get goals => 'Goals';

	/// en: 'History'
	String get history => 'History';

	/// en: 'Home'
	String get home => 'Home';

	/// en: 'Lists'
	String get lists => 'Lists';

	/// en: 'Main navigation'
	String get mainLabel => 'Main navigation';

	/// en: 'Manga'
	String get manga => 'Manga';

	/// en: 'Movies'
	String get movie => 'Movies';

	/// en: 'Seasons'
	String get seasons => 'Seasons';

	/// en: 'Settings'
	String get settings => 'Settings';

	/// en: 'Statistics'
	String get stats => 'Statistics';

	/// en: 'Tools'
	String get toolsLabel => 'Tools';

	/// en: 'TV Shows'
	String get tvshow => 'TV Shows';

	/// en: 'Comics'
	String get presetComics => 'Comics';

	/// en: 'Light Novels'
	String get presetLightNovels => 'Light Novels';
}

// Path: profileFlow
class Translations$profileFlow$en {
	Translations$profileFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Remove the active connection “{name: String}”?'
	String removeActive({required String name}) => 'Remove the active connection “${name}”?';

	/// en: 'The current session will end. You can then select another server or enter an address.'
	String get chooseNext => 'The current session will end. You can then select another server or enter an address.';

	/// en: 'Only the client closes. The server keeps running.'
	String get remoteClose => 'Only the client closes. The server keeps running.';

	/// en: 'Access denied'
	String get forbidden => 'Access denied';

	/// en: 'Permission to read the source list was denied.'
	String get sourcesDenied => 'Permission to read the source list was denied.';
}

// Path: progress
class Translations$progress$en {
	Translations$progress$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Completed'
	String get completedBadge => 'Completed';

	/// Completed duration summary with action {verb} and formatted {minutes}
	///
	/// en: '{verb: String} {minutes: String} min'
	String doneMinutes({required String verb, required String minutes}) => '${verb} ${minutes} min';

	/// Duration formatted in whole hours ({hours})
	///
	/// en: '{hours: num} h'
	String durationH({required num hours}) => '${hours} h';

	/// Duration formatted in hours and minutes ({hours}, {minutes})
	///
	/// en: '{hours: num} h {minutes: num} min'
	String durationHM({required num hours, required num minutes}) => '${hours} h ${minutes} min';

	/// Duration formatted in minutes ({minutes})
	///
	/// en: '{minutes: num} min'
	String durationM({required num minutes}) => '${minutes} min';

	/// Estimated completion date {date} and days remaining ({days})
	///
	/// en: 'finish ~{date: String} ({days: num} d)'
	String finishAt({required String date, required num days}) => 'finish ~${date} (${days} d)';

	/// en: 'Finished on'
	String get finishedOn => 'Finished on';

	/// en: 'Click to enter number'
	String get manualInputTitle => 'Click to enter number';

	/// en: 'min'
	String get minShort => 'min';

	/// Formatted short duration in minutes ({minutes})
	///
	/// en: '{minutes: num} min'
	String minutesValue({required num minutes}) => '${minutes} min';

	/// en: 'Pace'
	String get paceLabel => 'Pace';

	/// Reading/watching pace suffix per day ({unit})
	///
	/// en: '{unit: String}/day'
	String pacePerDay({required String unit}) => '${unit}/day';

	/// en: 'Played'
	String get playedVerb => 'Played';

	/// en: 'Read'
	String get readVerb => 'Read';

	/// en: 'To finish'
	String get remainPlayVerb => 'To finish';

	/// en: 'Left to read'
	String get remainReadVerb => 'Left to read';

	/// en: 'Left to watch'
	String get remainWatchVerb => 'Left to watch';

	/// Remaining units text showing {remaining} left out of {total}
	///
	/// en: '{remaining: num} of {total: num} left'
	String remainingOf({required num remaining, required num total}) => '${remaining} of ${total} left';

	/// en: 'Remaining'
	String get remainingTimeLabel => 'Remaining';

	/// Season label with episode count ({season}, {count})
	///
	/// en: '{season: String}: {count: String}'
	String seasonEpisodesSummary({required String season, required String count}) => '${season}: ${count}';

	/// Season label with season number {n}
	///
	/// en: 'Season {n: num}'
	String seasonN({required num n}) => 'Season ${n}';

	/// Season header with watched {current} of {total} episodes
	///
	/// en: '{season: String} · {current: int}/{total: int}'
	String seasonProgressSummary({required String season, required int current, required int total}) => '${season} · ${current}/${total}';

	/// en: 'Start'
	String get startButton => 'Start';

	/// en: 'Start with chapter 1'
	String get startChapters => 'Start with chapter 1';

	/// en: 'Take the first step'
	String get startGeneric => 'Take the first step';

	/// en: 'Log your first hours'
	String get startHours => 'Log your first hours';

	/// en: 'Start with page 1'
	String get startPages => 'Start with page 1';

	/// en: 'Start with episode 1'
	String get startSeries => 'Start with episode 1';

	/// Total runtime caption ({time})
	///
	/// en: '{time: String} total'
	String totalDuration({required String time}) => '${time} total';

	/// en: 'Total'
	String get totalTimeLabel => 'Total';

	/// Unit duration and total runtime caption ({noun}, {unitDuration}, {totalDuration})
	///
	/// en: '{noun: String} {unitDuration: String} · {totalDuration: String} total'
	String unitAndTotalDuration({required String noun, required String unitDuration, required String totalDuration}) => '${noun} ${unitDuration} · ${totalDuration} total';

	/// Average duration per unit: unit noun {noun} and formatted duration {minutes}
	///
	/// en: '{noun: String} {minutes: String}'
	String unitDuration({required String noun, required String minutes}) => '${noun} ${minutes}';

	/// en: 'Chapter'
	String get unitNounChapter => 'Chapter';

	/// en: 'Page'
	String get unitNounPage => 'Page';

	/// en: 'Episode'
	String get unitNounSeries => 'Episode';

	/// en: 'ch.'
	String get unitShortCh => 'ch.';

	/// en: 'ep.'
	String get unitShortEp => 'ep.';

	/// en: 'h'
	String get unitShortH => 'h';

	/// en: 'pp.'
	String get unitShortPg => 'pp.';

	/// en: 'Chapters'
	String get unitsChapters => 'Chapters';

	/// en: 'Episodes'
	String get unitsEpisodes => 'Episodes';

	/// en: 'Hours'
	String get unitsHours => 'Hours';

	/// en: 'Pages'
	String get unitsPages => 'Pages';

	/// en: 'Watched'
	String get watchedVerb => 'Watched';
}

// Path: recoFlow
class Translations$recoFlow$en {
	Translations$recoFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Recommendations have not been requested yet.'
	String get notLoaded => 'Recommendations have not been requested yet.';

	/// en: 'Load from {source}'
	String load({required Object source}) => 'Load from ${source}';

	/// en: 'Refresh from {source}'
	String refresh({required Object source}) => 'Refresh from ${source}';

	/// en: 'Could not load recommendations. Try again.'
	String get failed => 'Could not load recommendations. Try again.';

	/// en: 'Go online to load recommendations.'
	String get offline => 'Go online to load recommendations.';

	/// en: 'No enabled source can recommend titles for this work.'
	String get unavailable => 'No enabled source can recommend titles for this work.';

	/// en: 'Could not check the available sources.'
	String get sourcesFailed => 'Could not check the available sources.';

	/// en: 'This recommendation could not be opened.'
	String get cannotOpen => 'This recommendation could not be opened.';
}

// Path: searchAliases
class Translations$searchAliases$en {
	Translations$searchAliases$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Quick search aliases'
	String get title => 'Quick search aliases';

	/// en: 'Put a command starting with / or {backslash: String} anywhere in your query. Join category and source aliases with a hyphen. Double the slash at the start of a word to search for it literally.'
	String description({required String backslash}) => 'Put a command starting with / or ${backslash} anywhere in your query. Join category and source aliases with a hyphen. Double the slash at the start of a word to search for it literally.';

	/// en: '{backslash: String}gm-steam Hollow /an Frieren {backslash: String}steam Hollow Hollow /game'
	String examples({required String backslash}) => '${backslash}gm-steam Hollow    /an Frieren    ${backslash}steam Hollow    Hollow /game';

	/// Command tokens shared by all app languages. Keep both the aliases and their targets unchanged.
	Map<String, String> get defaults => {
		'gm': 'game',
		'game': 'game',
		'games': 'game',
		'игры': 'game',
		'an': 'anime',
		'anime': 'anime',
		'аниме': 'anime',
		'mg': 'manga',
		'manga': 'manga',
		'манга': 'manga',
		'bk': 'book',
		'book': 'book',
		'books': 'book',
		'книги': 'book',
		'mv': 'movie',
		'movie': 'movie',
		'movies': 'movie',
		'фильмы': 'movie',
		'tv': 'tvshow',
		'series': 'tvshow',
		'сериалы': 'tvshow',
		'steam': 'steam',
		'anilist': 'anilist',
		'animelib': 'animelib',
		'mangalib': 'mangalib',
		'hentailib': 'hentailib',
		'shikimori': 'shikimori',
		'anixart': 'anixart',
		'rawg': 'rawg',
		'tmdb': 'tmdb',
		'openlibrary': 'openlibrary',
		'livelib': 'livelib',
		'kitsu': 'kitsu',
		'mangadex': 'mangadex',
		'mangaupdates': 'mangaupdates',
	};

	/// en: 'Categories ({count: int})'
	String categories({required int count}) => 'Categories (${count})';

	/// en: 'Sources ({count: int})'
	String sources({required int count}) => 'Sources (${count})';

	/// en: 'Reset'
	String get reset => 'Reset';

	/// en: 'Restore default search aliases'
	String get resetHint => 'Restore default search aliases';

	/// en: 'Automatically search external sources when the library has no matches'
	String get autoExternalSearch => 'Automatically search external sources when the library has no matches';

	/// en: 'Add alias for {target: String}'
	String add({required String target}) => 'Add alias for ${target}';

	/// en: 'Remove alias {alias: String}'
	String remove({required String alias}) => 'Remove alias ${alias}';

	/// en: 'Alias'
	String get placeholder => 'Alias';

	/// en: 'Enter an alias without spaces, hyphens, or slashes.'
	String get invalid => 'Enter an alias without spaces, hyphens, or slashes.';

	/// en: 'This alias is already in use.'
	String get duplicate => 'This alias is already in use.';

	/// en: 'The settings file contains invalid or duplicate search aliases.'
	String get invalidConfig => 'The settings file contains invalid or duplicate search aliases.';
}

// Path: searchFlow
class Translations$searchFlow$en {
	Translations$searchFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Incomplete search results for {categories: String}'
	String incomplete({required String categories}) => 'Incomplete search results for ${categories}';

	/// en: 'Retry affected categories'
	String get retry => 'Retry affected categories';

	/// en: 'Searching…'
	String get wait => 'Searching…';
}

// Path: searchModal
class Translations$searchModal$en {
	Translations$searchModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$searchModal$actions$en actions = Translations$searchModal$actions$en.internal(_root);

	/// en: 'Added'
	String get added => 'Added';

	/// en: 'All'
	String get allCategories => 'All';

	/// en: 'All / By priority'
	String get allSources => 'All / By priority';

	/// en: 'ISBN'
	String get badgeIsbn => 'ISBN';

	/// en: 'Link'
	String get badgeLink => 'Link';

	/// en: 'Search categories'
	String get categoriesLabel => 'Search categories';

	/// Close button on the external search modal
	///
	/// en: 'Close'
	String get close => 'Close';

	/// en: 'Search commands'
	String get commandHint => 'Search commands';

	/// en: 'Customize search aliases'
	String get commandSettings => 'Customize search aliases';

	/// en: 'Remove {name: String} filter'
	String removeFilter({required String name}) => 'Remove ${name} filter';

	/// en: 'Quick Search'
	String get quickSearchTitle => 'Quick Search';

	/// en: 'Search external sources'
	String get quickSearchExternal => 'Search external sources';

	/// en: 'Search external sources for “{query: String}”'
	String searchExternalFor({required String query}) => 'Search external sources for “${query}”';

	/// en: 'Settings and sections'
	String get settingsAndSections => 'Settings and sections';

	/// en: 'Settings only'
	String get settingsScope => 'Settings only';

	/// en: 'External sources'
	String get externalResults => 'External sources';

	/// en: 'Enter — Open'
	String get inspectorOpen => 'Enter — Open';

	/// en: 'Enter — View details'
	String get inspectorDetails => 'Enter — View details';

	/// en: 'Back to library search'
	String get backToLocal => 'Back to library search';

	/// en: 'Add manually'
	String get createManually => 'Add manually';

	/// en: 'Recent activity'
	String get quickSearchRecent => 'Recent activity';

	/// en: '↑↓ Select · Enter Open · Tab Command · Shift+Enter External · Esc Close'
	String get quickSearchShortcuts => '↑↓ Select · Enter Open · Tab Command · Shift+Enter External · Esc Close';

	/// en: 'No matching commands'
	String get quickSearchNoCommands => 'No matching commands';

	/// en: 'Also known as {title: String}'
	String quickSearchMatched({required String title}) => 'Also known as ${title}';

	/// en: 'Reading'
	String get quickSearchReading => 'Reading';

	/// en: 'Watching'
	String get quickSearchWatching => 'Watching';

	/// en: 'Playing'
	String get quickSearchPlaying => 'Playing';

	/// en: '(one) {{count: num} part} (other) {{count: num} parts}'
	String quickSearchParts({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} part',
		other: '${count} parts',
	);

	/// en: '💾 {name: String} (Offline)'
	String offlineDatabaseName({required String name}) => '💾 ${name} (Offline)';

	late final Translations$searchModal$countUnits$en countUnits = Translations$searchModal$countUnits$en.internal(_root);

	/// Active creator filter chip label ({name})
	///
	/// en: 'Creator filter: {name: String}'
	String creatorFilter({required String name}) => 'Creator filter: ${name}';

	/// en: 'Could not find title by direct link.'
	String get directLinkError => 'Could not find title by direct link.';

	/// en: 'base title match'
	String get duplicateBaseTitle => 'base title match';

	/// en: 'Cancel'
	String get duplicateCancel => 'Cancel';

	/// en: 'This title seems to already be added from another source. What should we do?'
	String get duplicateDescription => 'This title seems to already be added from another source. What should we do?';

	/// en: 'exact title match'
	String get duplicateExactName => 'exact title match';

	/// en: 'Merge into existing'
	String get duplicateMerge => 'Merge into existing';

	/// en: 'same source record'
	String get duplicateSameSource => 'same source record';

	/// en: 'Create separate entry'
	String get duplicateSeparate => 'Create separate entry';

	/// en: 'Title is already in the library'
	String get duplicateTitle => 'Title is already in the library';

	/// en: 'Try a different query or switch categories.'
	String get emptyHint => 'Try a different query or switch categories.';

	/// en: 'At least 2 characters — results come from external databases.'
	String get emptyQueryHint => 'At least 2 characters — results come from external databases.';

	/// en: 'Enter a title to search…'
	String get emptyQueryTitle => 'Enter a title to search…';

	/// en: 'Nothing found'
	String get emptyTitle => 'Nothing found';

	/// en: 'Check your connection or try a different query.'
	String get errorHint => 'Check your connection or try a different query.';

	/// en: 'External databases'
	String get eyebrow => 'External databases';

	/// en: '✓ Found via direct link'
	String get foundViaDirectLink => '✓ Found via direct link';

	/// en: 'Go to title'
	String get goToTitle => 'Go to title';

	/// en: 'In library'
	String get inLibrary => 'In library';

	/// en: 'Search titles'
	String get inputLabel => 'Search titles';

	/// en: 'This source is already linked to the existing entry'
	String get mergeConflictToast => 'This source is already linked to the existing entry';

	/// en: 'Source linked and data merged'
	String get mergeToast => 'Source linked and data merged';

	/// Search input placeholder parameterized by selected category ({category})
	///
	/// en: 'Search: {category: String}…'
	String placeholder({required String category}) => 'Search: ${category}…';

	/// en: 'Details'
	String get preview => 'Details';

	/// en: 'Force refresh (bypass cache)'
	String get refreshResultsTooltip => 'Force refresh (bypass cache)';

	/// en: 'Back to a regular search'
	String get resetCreatorFilter => 'Back to a regular search';

	/// en: 'Searching…'
	String get searching => 'Searching…';

	/// Button expanding remaining search results ({count})
	///
	/// en: 'Show more ({count: num})'
	String showMoreCount({required num count}) => 'Show more (${count})';

	/// en: 'Source'
	String get sourceLabel => 'Source';

	/// en: 'Search titles'
	String get title => 'Search titles';

	/// en: 'Unknown author'
	String get unknownAuthor => 'Unknown author';

	/// en: 'Unsupported domain for direct link search.'
	String get unsupportedLinkError => 'Unsupported domain for direct link search.';
}

// Path: selectFlow
class Translations$selectFlow$en {
	Translations$selectFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Select titles'
	String get select => 'Select titles';

	/// en: 'Selected — {count: int}'
	String selected({required int count}) => 'Selected — ${count}';

	/// en: 'Select individual titles. All matches and section selections respect active filters, including titles beyond the preview. Groups are excluded. Filtering out a title clears its selection.'
	String get individual => 'Select individual titles. All matches and section selections respect active filters, including titles beyond the preview. Groups are excluded. Filtering out a title clears its selection.';

	/// en: 'Group unavailable for selection — {name: String}'
	String group({required String name}) => 'Group unavailable for selection — ${name}';

	/// en: 'Add to list'
	String get add => 'Add to list';

	/// en: 'Choose a manual list'
	String get choose => 'Choose a manual list';

	/// en: 'Create a manual list in Lists first. Smart lists use rules.'
	String get empty => 'Create a manual list in Lists first. Smart lists use rules.';

	/// en: 'Confirmed in “{name: String}” — {count: int} of {total: int}'
	String confirmed({required String name, required int count, required int total}) => 'Confirmed in “${name}” — ${count} of ${total}';

	/// en: 'Unconfirmed — {count: int}'
	String unconfirmed({required int count}) => 'Unconfirmed — ${count}';

	/// en: 'Not sent — {count: int}'
	String pending({required int count}) => 'Not sent — ${count}';

	/// en: 'Stop after this title'
	String get stop => 'Stop after this title';

	/// en: 'Finishing the current request…'
	String get stopping => 'Finishing the current request…';

	/// en: 'Selection changed. Close this window and review the selected titles.'
	String get changed => 'Selection changed. Close this window and review the selected titles.';

	/// en: 'All matches'
	String get matches => 'All matches';

	/// en: 'Select section — {name: String}'
	String section({required String name}) => 'Select section — ${name}';

	/// en: 'Waiting for all matches…'
	String get waiting => 'Waiting for all matches…';
}

// Path: serverConnect
class Translations$serverConnect$en {
	Translations$serverConnect$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Connect to a Tsundoku server'
	String get title => 'Connect to a Tsundoku server';

	/// en: 'Choose a saved server or enter its address.'
	String get subtitle => 'Choose a saved server or enter its address.';

	/// en: 'Saved servers'
	String get savedServers => 'Saved servers';

	/// en: 'Refresh status'
	String get refreshStatus => 'Refresh status';

	/// en: 'Edit connection'
	String get editConnection => 'Edit connection';

	/// en: 'New connection'
	String get newConnection => 'New connection';

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Name (optional)'
	String get nameLabel => 'Name (optional)';

	/// en: 'For example, Home NAS'
	String get nameExample => 'For example, Home NAS';

	/// en: 'Server URL'
	String get urlLabel => 'Server URL';

	/// en: 'http://192.168.1.50:5000'
	String get localUrlPlaceholder => 'http://192.168.1.50:5000';

	/// en: 'https://tsundoku.example.org'
	String get remoteUrlPlaceholder => 'https://tsundoku.example.org';

	/// en: 'tsk_live_...'
	String get tokenPlaceholder => 'tsk_live_...';

	/// en: 'API token (optional)'
	String get tokenLabel => 'API token (optional)';

	/// en: 'Connect and save'
	String get connectAndSave => 'Connect and save';

	/// en: 'Find local server'
	String get discover => 'Find local server';

	/// en: 'Online'
	String get online => 'Online';

	/// en: 'Token required'
	String get needsToken => 'Token required';

	/// en: 'Offline'
	String get offline => 'Offline';

	/// en: 'Checking…'
	String get checking => 'Checking…';

	/// en: 'Connect'
	String get connect => 'Connect';

	/// en: 'Edit'
	String get edit => 'Edit';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Enter a valid server URL, such as https://tsundoku.example.org.'
	String get enterUrl => 'Enter a valid server URL, such as https://tsundoku.example.org.';

	/// en: 'The server is unavailable.'
	String get unavailable => 'The server is unavailable.';

	/// en: 'Could not connect to {name: String}. {reason: String}'
	String profileUnavailable({required String name, required String reason}) => 'Could not connect to ${name}. ${reason}';

	/// en: 'Could not find a local server.'
	String get notFound => 'Could not find a local server.';

	/// en: 'Tsundoku server'
	String get serverName => 'Tsundoku server';

	/// en: 'Local server'
	String get localServer => 'Local server';

	/// en: 'Port {port: int}'
	String localPort({required int port}) => 'Port ${port}';

	/// en: 'A valid API token is required.'
	String get tokenRequired => 'A valid API token is required.';

	/// en: 'Use HTTPS to send an API token to a remote server.'
	String get insecureToken => 'Use HTTPS to send an API token to a remote server.';

	/// en: 'The server returned status {code: int}.'
	String serverStatusCode({required int code}) => 'The server returned status ${code}.';

	/// en: 'Server switched'
	String get serverSwitched => 'Server switched';

	/// en: 'Edit server'
	String get editServer => 'Edit server';

	/// en: 'Add Tsundoku server'
	String get addTsundokuServer => 'Add Tsundoku server';

	/// en: 'Server address (URL:port)'
	String get serverAddressWithPort => 'Server address (URL:port)';

	/// en: 'Connection saved'
	String get connectionSaved => 'Connection saved';

	/// en: 'The active server was updated.'
	String get activeServerUpdated => 'The active server was updated.';

	/// en: 'Servers and connections'
	String get serversAndConnections => 'Servers and connections';

	/// en: 'Connect to a local or remote Tsundoku server. Switching clears the cache and loads the selected library immediately.'
	String get serversAndConnectionsDescription => 'Connect to a local or remote Tsundoku server. Switching clears the cache and loads the selected library immediately.';

	/// en: 'Add server'
	String get addServer => 'Add server';

	/// en: 'Current connection'
	String get currentConnection => 'Current connection';

	/// en: 'Active'
	String get activeConnection => 'Active';

	/// en: 'Switch'
	String get switchServer => 'Switch';
}

// Path: settings
class Translations$settings$en {
	Translations$settings$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Check again'
	String get storageCheckAgain => 'Check again';

	/// en: 'Settings accepted. The server has not confirmed the selected folder yet.'
	String get storageUnconfirmed => 'Settings accepted. The server has not confirmed the selected folder yet.';

	/// en: 'Restarting the server...'
	String get storageApplying => 'Restarting the server...';

	/// en: 'Start'
	String get storageConfirm => 'Start';

	/// en: 'Custom path'
	String get storageCustom => 'Custom path';

	/// en: 'Default (System folder)'
	String get storageDefault => 'Default (System folder)';

	/// en: 'Near application (Portable mode)'
	String get storagePortable => 'Near application (Portable mode)';

	/// en: 'Welcome to Tsundoku! Where to store your data?'
	String get storageSetupRequired => 'Welcome to Tsundoku! Where to store your data?';
}

// Path: settingsModal
class Translations$settingsModal$en {
	Translations$settingsModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$settingsModal$apiTokens$en apiTokens = Translations$settingsModal$apiTokens$en.internal(_root);
	late final Translations$settingsModal$appearance$en appearance = Translations$settingsModal$appearance$en.internal(_root);
	late final Translations$settingsModal$backup$en backup = Translations$settingsModal$backup$en.internal(_root);
	late final Translations$settingsModal$closeBehavior$en closeBehavior = Translations$settingsModal$closeBehavior$en.internal(_root);
	late final Translations$settingsModal$confirmMemory$en confirmMemory = Translations$settingsModal$confirmMemory$en.internal(_root);
	late final Translations$settingsModal$exitApp$en exitApp = Translations$settingsModal$exitApp$en.internal(_root);
	late final Translations$settingsModal$launchMode$en launchMode = Translations$settingsModal$launchMode$en.internal(_root);
	late final Translations$settingsModal$reading$en reading = Translations$settingsModal$reading$en.internal(_root);
	late final Translations$settingsModal$search$en search = Translations$settingsModal$search$en.internal(_root);
	late final Translations$settingsModal$sources$en sources = Translations$settingsModal$sources$en.internal(_root);
	late final Translations$settingsModal$storage$en storage = Translations$settingsModal$storage$en.internal(_root);
	late final Translations$settingsModal$tabs$en tabs = Translations$settingsModal$tabs$en.internal(_root);

	/// en: 'Settings'
	String get title => 'Settings';

	late final Translations$settingsModal$update$en update = Translations$settingsModal$update$en.internal(_root);
	late final Translations$settingsModal$sections$en sections = Translations$settingsModal$sections$en.internal(_root);
}

// Path: shellFlow
class Translations$shellFlow$en {
	Translations$shellFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Couldn’t check where this server stores your library.'
	String get storageCheckFailed => 'Couldn’t check where this server stores your library.';
}

// Path: smartFlow
class Translations$smartFlow$en {
	Translations$smartFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Checking matches…'
	String get loading => 'Checking matches…';

	/// en: 'Check the rule values and ranges.'
	String get invalid => 'Check the rule values and ranges.';

	/// en: 'Saved rules could not be read. Choose new rules before saving.'
	String get unreadable => 'Saved rules could not be read. Choose new rules before saving.';

	/// en: 'Preview unavailable'
	String get unavailable => 'Preview unavailable';
}

// Path: sort
class Translations$sort$en {
	Translations$sort$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Date added'
	String get created => 'Date added';

	/// Dropdown label for sorting media cards
	///
	/// en: 'Sort'
	String get label => 'Sort';

	/// en: 'Newest first'
	String get newest => 'Newest first';

	/// en: 'Oldest first'
	String get oldest => 'Oldest first';

	/// en: 'Top rated'
	String get rating => 'Top rated';

	/// en: 'Alphabetical'
	String get title => 'Alphabetical';

	/// en: 'Recently active'
	String get updated => 'Recently active';

	/// en: 'Sort priority'
	String get priorityTitle => 'Sort priority';

	/// en: 'Titles'
	String get titlesTab => 'Titles';

	/// en: 'Status group order'
	String get statusGroupsOrder => 'Status group order';

	/// en: 'Reset'
	String get reset => 'Reset';

	/// en: 'Descending'
	String get descending => 'Descending';

	/// en: 'Ascending'
	String get ascending => 'Ascending';

	late final Translations$sort$criteria$en criteria = Translations$sort$criteria$en.internal(_root);
	late final Translations$sort$shortCriteria$en shortCriteria = Translations$sort$shortCriteria$en.internal(_root);
}

// Path: staleTriage
class Translations$staleTriage$en {
	Translations$staleTriage$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Triage action button to mark a stale title as Dropped
	///
	/// en: 'Drop'
	String get actionDrop => 'Drop';

	/// Triage action button to return a stale title to active focus
	///
	/// en: 'Focus'
	String get actionFocus => 'Focus';

	/// en: 'Pause'
	String get actionOnHold => 'Pause';

	/// en: 'To Planned'
	String get actionToPlanned => 'To Planned';

	/// Badge showing how many days ({days}) a title has been inactive since {date}
	///
	/// en: '⏱ Inactive: {days: num} d (since {date: String})'
	String daysInactive({required num days, required String date}) => '⏱ Inactive: ${days} d (since ${date})';

	/// Counter showing how many stale backlog items were found ({count})
	///
	/// en: 'Stale items found: {count: num}'
	String foundCount({required num count}) => 'Stale items found: ${count}';

	/// en: 'inactive >180 d'
	String get staleBadge => 'inactive >180 d';

	/// Home toolbar badge showing {count} stale titles inactive >180 days
	///
	/// en: '(one) {{count: num} inactive >180 d} (other) {{count: num} inactive >180 d}'
	String staleCountBadge({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} inactive >180 d',
		other: '${count} inactive >180 d',
	);

	/// en: 'In-progress titles you haven't returned to in a while. Declutter your list in 1 click.'
	String get staleTriageSubtitle => 'In-progress titles you haven\'t returned to in a while. Declutter your list in 1 click.';

	/// en: 'Stale Backlog Triage'
	String get staleTriageTitle => 'Stale Backlog Triage';

	/// en: '180 days (6 mo)'
	String get threshold180 => '180 days (6 mo)';

	/// en: '1 year (365 d)'
	String get threshold365 => '1 year (365 d)';

	/// en: '90 days (3 mo)'
	String get threshold90 => '90 days (3 mo)';

	/// en: 'Marked as dropped'
	String get toastDropped => 'Marked as dropped';

	/// en: 'Returned to focus'
	String get toastFocus => 'Returned to focus';

	/// en: 'Paused'
	String get toastOnHold => 'Paused';

	/// en: 'Moved to planned'
	String get toastPlanned => 'Moved to planned';

	/// en: 'Review abandoned titles →'
	String get triageActionLink => 'Review abandoned titles →';

	/// Empty-state message when no titles are inactive for more than {threshold} days
	///
	/// en: '(one) {There are no abandoned titles older than {threshold: num} day in your backlog. Attention is free for current stories.} (other) {There are no abandoned titles older than {threshold: num} days in your backlog. Attention is free for current stories.}'
	String triageCompleteText({required num threshold}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(threshold,
		one: 'There are no abandoned titles older than ${threshold} day in your backlog. Attention is free for current stories.',
		other: 'There are no abandoned titles older than ${threshold} days in your backlog. Attention is free for current stories.',
	);

	/// en: 'Great job!'
	String get triageCompleteTitle => 'Great job!';
}

// Path: stats
class Translations$stats$en {
	Translations$stats$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Library achievements'
	String get achievements => 'Library achievements';

	/// en: 'Activity streak'
	String get activityStreak => 'Activity streak';

	/// en: 'Anime'
	String get anime => 'Anime';

	/// en: 'Average rating by category'
	String get averageByCategory => 'Average rating by category';

	/// en: 'Average'
	String get averagePrefix => 'Average';

	/// en: 'Average rating'
	String get averageScore => 'Average rating';

	/// Rating psychology average score pill ({score})
	///
	/// en: 'Average: {score: num} ★'
	String averageScoreChip({required num score}) => 'Average: ${score} ★';

	/// en: 'Library balance (Tsundoku Index)'
	String get backlogTitle => 'Library balance (Tsundoku Index)';

	late final Translations$stats$badges$en badges = Translations$stats$badges$en.internal(_root);

	/// en: '🟡 A healthy cultural balance. Your collection keeps growing and getting explored.'
	String get balancedVerdict => '🟡 A healthy cultural balance. Your collection keeps growing and getting explored.';

	/// en: 'Books'
	String get books => 'Books';

	/// en: 'Books read'
	String get booksCompleted => 'Books read';

	/// en: 'Chapters read'
	String get chapters => 'Chapters read';

	/// Chapters metric with formatted {count}
	///
	/// en: '{count: String} ch.'
	String chaptersFormattedValue({required String count}) => '${count} ch.';

	/// en: 'ch.'
	String get chaptersShort => 'ch.';

	/// en: 'Completed'
	String get completed => 'Completed';

	/// Annual total badge on the monthly completions chart ({count})
	///
	/// en: '{count: num} this year'
	String completedInYear({required num count}) => '${count} this year';

	/// en: 'Completed'
	String get completedItems => 'Completed';

	/// Monthly completions bar tooltip ({date}, {completedText})
	///
	/// en: '{date: String}: {completedText: String}'
	String completedOnDateTooltip({required String date, required String completedText}) => '${date}: ${completedText}';

	/// Chart tooltip suffix showing {count} completed titles in a month
	///
	/// en: '{count: num} completed'
	String completedTooltip({required num count}) => '${count} completed';

	/// en: 'Your library is empty. Add your first titles!'
	String get emptyVerdict => 'Your library is empty. Add your first titles!';

	/// en: 'Episodes watched'
	String get episodes => 'Episodes watched';

	/// Episodes metric with formatted {count}
	///
	/// en: '{count: String} ep.'
	String episodesFormattedValue({required String count}) => '${count} ep.';

	/// en: 'ep.'
	String get episodesShort => 'ep.';

	/// en: 'Games'
	String get games => 'Games';

	/// en: 'Games completed'
	String get gamesCompleted => 'Games completed';

	late final Translations$stats$genreCategories$en genreCategories = Translations$stats$genreCategories$en.internal(_root);

	/// en: 'Activity over the past year'
	String get heatmapTitle => 'Activity over the past year';

	/// Activity heatmap day tooltip showing {date} and {count} actions
	///
	/// en: '(one) {{date: String}: {count: num} action} (other) {{date: String}: {count: num} actions} (zero) {{date: String}: 0 actions}'
	String heatmapTooltip({required num count, required String date}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${date}: ${count} action',
		other: '${date}: ${count} actions',
		zero: '${date}: 0 actions',
	);

	/// Activity heatmap header showing total {count} actions over the year
	///
	/// en: '(one) {{count: num} action this year} (other) {{count: num} actions this year} (zero) {0 actions this year}'
	String heatmapTotal({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} action this year',
		other: '${count} actions this year',
		zero: '0 actions this year',
	);

	/// Hero banner subtitle showing total equivalent days spent ({days})
	///
	/// en: '{days: String} days of stories, worlds, and adventures.'
	String heroSubtitle({required String days}) => '${days} days of stories, worlds, and adventures.';

	/// Hero banner headline summarizing {hours} spent across {titles}
	///
	/// en: 'You spent {hours: String} hours across {titles: String} titles.'
	String heroTitle({required String hours, required String titles}) => 'You spent ${hours} hours across ${titles} titles.';

	/// en: 'Hours played'
	String get hours => 'Hours played';

	/// Hours badge with formatted {hours}
	///
	/// en: '{hours: String} h'
	String hoursFormattedValue({required String hours}) => '${hours} h';

	/// en: 'h'
	String get hoursShort => 'h';

	/// Hours badge with numeric {hours}
	///
	/// en: '{hours: num} h'
	String hoursValue({required num hours}) => '${hours} h';

	/// en: 'In progress'
	String get inProgress => 'In progress';

	/// en: 'In progress'
	String get inProgressItems => 'In progress';

	/// en: 'Less'
	String get less => 'Less';

	/// en: 'Manga'
	String get manga => 'Manga';

	/// en: 'Activity over 12 months'
	String get monthlyActivity => 'Activity over 12 months';

	late final Translations$stats$months$en months = Translations$stats$months$en.internal(_root);

	/// en: 'More'
	String get more => 'More';

	/// en: 'Movies'
	String get movies => 'Movies';

	/// en: 'Movies watched'
	String get moviesCompleted => 'Movies watched';

	/// en: 'Pages read'
	String get pages => 'Pages read';

	/// Pages metric with formatted {count}
	///
	/// en: '{count: String} pp.'
	String pagesFormattedValue({required String count}) => '${count} pp.';

	/// en: 'pp.'
	String get pagesShort => 'pp.';

	/// en: 'Planned'
	String get planned => 'Planned';

	/// en: 'Planned'
	String get plannedItems => 'Planned';

	/// en: '🟢 Highly productive! You finish more than half of what you start. Your backlog is under control.'
	String get productiveVerdict => '🟢 Highly productive! You finish more than half of what you start. Your backlog is under control.';

	/// en: 'Progress'
	String get progress => 'Progress';

	/// en: 'Rating distribution'
	String get ratingDistribution => 'Rating distribution';

	/// en: 'Rating breakdown'
	String get ratingPsychology => 'Rating breakdown';

	/// en: 'All with progress'
	String get scopeAll => 'All with progress';

	/// en: 'Completed only'
	String get scopeCompleted => 'Completed only';

	/// Stacked bar tooltip showing category {label}, {count}, and {percent}%
	///
	/// en: '{label: String}: {count: num} ({percent: num}%)'
	String segmentTooltip({required String label, required num count, required num percent}) => '${label}: ${count} (${percent}%)';

	/// en: 'TV shows'
	String get series => 'TV shows';

	/// Hero metric showing consecutive active days ({count})
	///
	/// en: '(one) {{count: num} active day in a row} (other) {{count: num} active days in a row} (zero) {0 active days in a row}'
	String streakDays({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} active day in a row',
		other: '${count} active days in a row',
		zero: '0 active days in a row',
	);

	/// en: 'Summary'
	String get tabSummary => 'Summary';

	/// en: 'Taste profile'
	String get tabTaste => 'Taste profile';

	late final Translations$stats$taste$en taste = Translations$stats$taste$en.internal(_root);

	/// en: 'Statistics'
	String get title => 'Statistics';

	/// en: 'Top genres'
	String get topGenres => 'Top genres';

	/// en: 'Titles in library'
	String get totalItems => 'Titles in library';

	/// en: 'Total time'
	String get totalTime => 'Total time';

	/// en: 'The spirit of Tsundoku! Your planned stack is full of future discoveries. Pick a title for tonight.'
	String get tsundokuVerdict => 'The spirit of Tsundoku! Your planned stack is full of future discoveries. Pick a title for tonight.';

	/// en: 'UNLOCKED ✓'
	String get unlocked => 'UNLOCKED ✓';

	/// Achievement counter showing {count} of 6 badges unlocked ({percent}%)
	///
	/// en: '{count: num} of 6 unlocked ({percent: num}%)'
	String unlockedCount({required num count, required num percent}) => '${count} of 6 unlocked (${percent}%)';

	/// en: 'Most drops happen early, before 20% progress.'
	String get dropInsightEarly => 'Most drops happen early, before 20% progress.';

	/// en: 'A large share of drops occur late, after 70% progress.'
	String get dropInsightLate => 'A large share of drops occur late, after 70% progress.';

	/// en: 'Drops are spread evenly across progress stages.'
	String get dropInsightEven => 'Drops are spread evenly across progress stages.';

	/// en: 'No genre data for this category'
	String get noGenresInCategory => 'No genre data for this category';
}

// Path: statsFlow
class Translations$statsFlow$en {
	Translations$statsFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Titles without a progress estimate — {count: num}'
	String unmeasurableDrops({required num count}) => 'Titles without a progress estimate — ${count}';
}

// Path: status
class Translations$status$en {
	Translations$status$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Filter chip showing items of any tracking status
	///
	/// en: 'All'
	String get all => 'All';

	/// en: 'Completed'
	String get completed => 'Completed';

	/// en: 'Dropped'
	String get dropped => 'Dropped';

	/// en: 'In progress'
	String get inProgress => 'In progress';

	/// Section or field label for the media tracking status
	///
	/// en: 'Status'
	String get label => 'Status';

	/// Media status meaning watching/reading is temporarily on hold
	///
	/// en: 'On hold'
	String get paused => 'On hold';

	/// Media status meaning the user plans to start this title
	///
	/// en: 'Planned'
	String get planned => 'Planned';
}

// Path: timeBudget
class Translations$timeBudget$en {
	Translations$timeBudget$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Apply'
	String get applyCustomTime => 'Apply';

	/// en: 'Time…'
	String get customTimePlaceholder => 'Time…';

	/// Empty-state hint when no backlog title fits inside {timeLabel}
	///
	/// en: 'Nothing in your backlog fits in {timeLabel: String}. Try choosing a longer time slot or adding shorter titles.'
	String emptyHint({required String timeLabel}) => 'Nothing in your backlog fits in ${timeLabel}. Try choosing a longer time slot or adding shorter titles.';

	/// en: 'Nothing fits this time slot'
	String get emptyTitle => 'Nothing fits this time slot';

	/// en: 'Available time'
	String get filterTitle => 'Available time';

	late final Translations$timeBudget$options$en options = Translations$timeBudget$options$en.internal(_root);

	/// en: 'Reset'
	String get reset => 'Reset';

	/// Summary line showing {fitting} matching titles and optional {finishable} finishable now
	///
	/// en: '(one) {Matching titles: {fitting: num} • 🔥 Can finish: {finishable: num}} (other) {Matching titles: {fitting: num} • 🔥 Can finish: {finishable: num}} (zero) {Matching titles: {fitting: num}}'
	String summary({required num finishable, required num fitting}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(finishable,
		one: 'Matching titles: ${fitting} • 🔥 Can finish: ${finishable}',
		other: 'Matching titles: ${fitting} • 🔥 Can finish: ${finishable}',
		zero: 'Matching titles: ${fitting}',
	);

	/// en: 'h'
	String get unitHours => 'h';

	/// en: 'min'
	String get unitMin => 'min';

	/// en: '{minutes: int}m'
	String chipMinutes({required int minutes}) => '${minutes}m';

	/// en: '{hours: String}h'
	String chipHours({required String hours}) => '${hours}h';

	/// en: '{hours: int}h {minutes: int}m'
	String chipHoursMinutes({required int hours, required int minutes}) => '${hours}h ${minutes}m';

	/// en: '🔥 Entire: {minutes: int} min'
	String movieEntire({required int minutes}) => '🔥 Entire: ${minutes} min';

	/// en: '🔥 Finish: {count: int} ep. (~{minutes: int} min)'
	String episodesFinish({required int count, required int minutes}) => '🔥 Finish: ${count} ep. (~${minutes} min)';

	/// en: 'Watch: {count: int} ep. (~{minutes: int} min)'
	String episodesSession({required int count, required int minutes}) => 'Watch: ${count} ep. (~${minutes} min)';

	/// en: '1 ep. (~{minutes: int} min)'
	String oneEpisode({required int minutes}) => '1 ep. (~${minutes} min)';

	/// en: '🔥 Finish: {count: int} pp. (~{minutes: int} min)'
	String pagesFinish({required int count, required int minutes}) => '🔥 Finish: ${count} pp. (~${minutes} min)';

	/// en: 'In session: ~{count: int} pp.'
	String pagesSession({required int count}) => 'In session: ~${count} pp.';

	/// en: '🔥 Finish: {count: int} ch. (~{minutes: int} min)'
	String chaptersFinish({required int count, required int minutes}) => '🔥 Finish: ${count} ch. (~${minutes} min)';

	/// en: 'You can read: ~{count: int} ch.'
	String chaptersSession({required int count}) => 'You can read: ~${count} ch.';

	/// en: '~1 ch. (~{minutes: int} min)'
	String oneChapter({required int minutes}) => '~1 ch. (~${minutes} min)';

	/// en: 'Gaming session: {minutes: int} min'
	String gameSession({required int minutes}) => 'Gaming session: ${minutes} min';
}

// Path: toast
class Translations$toast$en {
	Translations$toast$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'The action failed'
	String get actionFailed => 'The action failed';

	/// Tooltip for close button on a toast notification
	///
	/// en: 'Close'
	String get close => 'Close';

	/// en: 'Collapse'
	String get collapse => 'Collapse';

	/// en: 'The action completed successfully.'
	String get descActionDone => 'The action completed successfully.';

	/// en: 'The auth token is stored; requests to the source now run under your account.'
	String get descAuth => 'The auth token is stored; requests to the source now run under your account.';

	/// en: 'The account link was removed; the source stays available without auth.'
	String get descAuthOff => 'The account link was removed; the source stays available without auth.';

	/// en: 'The value was copied to the clipboard.'
	String get descCopied => 'The value was copied to the clipboard.';

	/// en: 'The new item was added to the library and is ready to use.'
	String get descCreated => 'The new item was added to the library and is ready to use.';

	/// en: 'The item was removed from the library permanently.'
	String get descDeleted => 'The item was removed from the library permanently.';

	/// en: 'Add at least one title to the library to get a recommendation.'
	String get descNoItems => 'Add at least one title to the library to get a recommendation.';

	/// en: 'The file was opened in the default system application.'
	String get descOpened => 'The file was opened in the default system application.';

	/// en: 'The choice was applied: the duplicate was handled as decided.'
	String get descResolved => 'The choice was applied: the duplicate was handled as decided.';

	/// en: 'Check the server connection and try again.'
	String get descRetry => 'Check the server connection and try again.';

	/// en: 'The file folder was revealed in the file manager.'
	String get descRevealed => 'The file folder was revealed in the file manager.';

	/// en: 'The changes are saved in the library and will survive a page reload.'
	String get descSaved => 'The changes are saved in the library and will survive a page reload.';

	/// en: 'The data was updated in the library.'
	String get descUpdated => 'The data was updated in the library.';

	/// en: 'Check the entered values and fix the highlighted fields.'
	String get descValidation => 'Check the entered values and fix the highlighted fields.';

	/// en: 'Expand'
	String get expand => 'Expand';

	/// en: 'Keep status'
	String get keepStatus => 'Keep status';

	/// Confirmation action button inside a toast notification
	///
	/// en: 'OK'
	String get ok => 'OK';

	/// Toast body explaining {title} moved to In Progress after incrementing progress from 0 to 1
	///
	/// en: 'Progress for “{title: String}” moved from 0 to 1, so the status was automatically set to “In progress”.'
	String statusAutoChangedDesc({required String title}) => 'Progress for “${title}” moved from 0 to 1, so the status was automatically set to “In progress”.';

	/// en: 'Status changed to “In progress”'
	String get statusAutoChangedTitle => 'Status changed to “In progress”';

	/// Action button inside a toast to revert the last operation
	///
	/// en: 'Undo'
	String get undo => 'Undo';
}

// Path: types
class Translations$types$en {
	Translations$types$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Book'
	String get book => 'Book';

	/// en: 'Game'
	String get game => 'Game';

	/// en: 'Manga'
	String get manga => 'Manga';

	/// en: 'Movie'
	String get movie => 'Movie';

	/// en: 'TV Show'
	String get tvshow => 'TV Show';
}

// Path: views
class Translations$views$en {
	Translations$views$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Smart lists are filled automatically by their rules.'
	String get smartMembershipHint => 'Smart lists are filled automatically by their rules.';

	/// en: 'All days'
	String get allDays => 'All days';

	/// en: 'Beat the Release'
	String get backlogSubtitle => 'Beat the Release';

	/// en: 'Backlog Deadlines'
	String get backlogTitle => 'Backlog Deadlines';

	/// en: 'All days'
	String get calendarAllDays => 'All days';

	/// Backlog deadline pace when < 1 {unit} per day (1 every {days} days)
	///
	/// en: '(one) {Pace: 1 {unit: String} every {days: num} day} (other) {Pace: 1 {unit: String} every {days: num} days}'
	String calendarBacklogPaceEveryDays({required num days, required String unit}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(days,
		one: 'Pace: 1 ${unit} every ${days} day',
		other: 'Pace: 1 ${unit} every ${days} days',
	);

	/// Backlog deadline pace when >= 1 {unit} per day ({rate})
	///
	/// en: 'Pace: ~{rate: String} {unit: String}/day'
	String calendarBacklogPacePerDay({required String rate, required String unit}) => 'Pace: ~${rate} ${unit}/day';

	/// en: 'Category'
	String get calendarCategoryLabel => 'Category';

	/// en: 'Icons'
	String get calendarCellModeIcons => 'Icons';

	/// en: 'Covers'
	String get calendarCellModePosters => 'Covers';

	/// en: 'Check'
	String get calendarCheckNow => 'Check';

	/// en: 'Check for updates'
	String get calendarCheckUpdatesTooltip => 'Check for updates';

	/// en: 'Checking...'
	String get calendarChecking => 'Checking...';

	/// en: 'Current month'
	String get calendarCurrentMonth => 'Current month';

	/// en: 'Dates of automatic checks for your ongoing titles and episode schedules will appear here'
	String get calendarEmptyHint => 'Dates of automatic checks for your ongoing titles and episode schedules will appear here';

	/// en: 'No scheduled events this month'
	String get calendarEmptyTitle => 'No scheduled events this month';

	/// en: 'Event type'
	String get calendarEventKindLabel => 'Event type';

	/// Calendar feed/day panel event counter ({count})
	///
	/// en: '(one) {1 event} (other) {{count: num} events} (zero) {0 events}'
	String calendarEventsCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '1 event',
		other: '${count} events',
		zero: '0 events',
	);

	/// en: 'Export .ICS'
	String get calendarExportIcs => 'Export .ICS';

	/// en: 'Download the calendar as iCalendar (Apple Calendar, Google Calendar, Thunderbird)'
	String get calendarExportIcsTitle => 'Download the calendar as iCalendar (Apple Calendar, Google Calendar, Thunderbird)';

	/// en: 'Episodes'
	String get calendarFilterAirDate => 'Episodes';

	/// en: 'All Events'
	String get calendarFilterAll => 'All Events';

	/// en: 'All categories'
	String get calendarFilterAllCategories => 'All categories';

	/// en: 'All events'
	String get calendarFilterAllEvents => 'All events';

	/// en: 'Auto-checks'
	String get calendarFilterAutoRefresh => 'Auto-checks';

	/// en: 'Hide auto-checks (releases & episodes only)'
	String get calendarFilterNoAutoRefresh => 'Hide auto-checks (releases & episodes only)';

	/// en: 'Episodes only'
	String get calendarFilterOnlyAirDate => 'Episodes only';

	/// en: 'Auto-checks only'
	String get calendarFilterOnlyAutoRefresh => 'Auto-checks only';

	/// en: 'Releases only'
	String get calendarFilterOnlyRelease => 'Releases only';

	/// en: 'Releases'
	String get calendarFilterRelease => 'Releases';

	/// Calendar feed card badge for auto-refresh check events
	///
	/// en: 'Check'
	String get calendarKindCheck => 'Check';

	/// Calendar feed card badge for upcoming episode events
	///
	/// en: 'Episode'
	String get calendarKindEpisode => 'Episode';

	/// Calendar feed card badge for release/other events
	///
	/// en: 'Event'
	String get calendarKindEvent => 'Event';

	/// Calendar cell overflow link showing {count} additional events
	///
	/// en: '+{count: num} more'
	String calendarMoreEvents({required num count}) => '+${count} more';

	/// en: 'Next month'
	String get calendarNextMonth => 'Next month';

	/// Selected day panel subtitle when no events exist
	///
	/// en: 'No events'
	String get calendarNoEvents => 'No events';

	/// Empty state message in calendar selected-day panel
	///
	/// en: 'No scheduled events on this date'
	String get calendarNoEventsOnDate => 'No scheduled events on this date';

	/// en: 'Previous month'
	String get calendarPrevMonth => 'Previous month';

	/// en: 'Reset'
	String get calendarReset => 'Reset';

	/// Prompt in calendar side panel before a day is selected
	///
	/// en: 'Select a day in the calendar'
	String get calendarSelectDay => 'Select a day in the calendar';

	/// en: 'Schedule of upcoming episodes, premieres and automatic chapter checks'
	String get calendarSubtitle => 'Schedule of upcoming episodes, premieres and automatic chapter checks';

	/// en: 'Release & Update Calendar'
	String get calendarTitle => 'Release & Update Calendar';

	/// en: 'Today'
	String get calendarToday => 'Today';

	/// en: 'Tomorrow'
	String get calendarTomorrow => 'Tomorrow';

	/// en: 'Upcoming Feed'
	String get calendarViewFeed => 'Upcoming Feed';

	/// en: 'Month View'
	String get calendarViewMonth => 'Month View';

	/// en: 'Clear history'
	String get clearHistory => 'Clear history';

	/// en: 'Delete activity events and current tracking dates? Dates from previous attempts will be kept.'
	String get confirmClearHistory => 'Delete activity events and current tracking dates? Dates from previous attempts will be kept.';

	/// en: 'Delete this history entry?'
	String get confirmDeleteHistoryEntry => 'Delete this history entry?';

	/// en: 'Mark titles as completed — they will appear here by year.'
	String get emptyChronicleHint => 'Mark titles as completed — they will appear here by year.';

	/// en: 'Chronicle is empty'
	String get emptyChronicleTitle => 'Chronicle is empty';

	/// en: 'Filter by date'
	String get filterByDate => 'Filter by date';

	/// en: 'Goals & Challenges'
	String get goalsTitle => 'Goals & Challenges';

	/// en: 'Group by type'
	String get groupByType => 'Group by type';

	/// History event description when achievement {title} is unlocked
	///
	/// en: 'Library achievements {title: String}'
	String historyAchievementUnlocked({required String title}) => 'Library achievements ${title}';

	/// en: 'History cleared'
	String get historyCleared => 'History cleared';

	/// Confirm button when deleting history entries
	///
	/// en: 'Delete'
	String get historyConfirmDeleteBtn => 'Delete';

	/// en: 'History entry deleted'
	String get historyEntryDeleted => 'History entry deleted';

	/// en: 'This shows start and completion dates from your media library.'
	String get historyHint => 'This shows start and completion dates from your media library.';

	/// History event description for progress change ({from} to {to})
	///
	/// en: 'Progress: {from: String} → {to: String}'
	String historyProgressChange({required String from, required String to}) => 'Progress: ${from} → ${to}';

	/// History event description for single progress point ({value})
	///
	/// en: 'Progress: {value: String}'
	String historyProgressSingle({required String value}) => 'Progress: ${value}';

	/// History event description for page reading progress ({from} to {to})
	///
	/// en: 'Read: {from: String} → {to: String}'
	String historyReadChange({required String from, required String to}) => 'Read: ${from} → ${to}';

	/// History event description for single page reading point ({value})
	///
	/// en: 'Read: {value: String}'
	String historyReadSingle({required String value}) => 'Read: ${value}';

	/// History event description for rating change ({from} to {to})
	///
	/// en: 'Score: {from: String} → {to: String}'
	String historyScoreChange({required String from, required String to}) => 'Score: ${from} → ${to}';

	/// History event description for status transition ({from} to {to})
	///
	/// en: 'Status: {from: String} → {to: String}'
	String historyStatusChange({required String from, required String to}) => 'Status: ${from} → ${to}';

	/// en: 'Activity history'
	String get historyTitle => 'Activity history';

	/// en: 'My library'
	String get homeTitle => 'My library';

	/// en: 'Include in-progress'
	String get includeInProgress => 'Include in-progress';

	/// en: 'Add to lists'
	String get listAddTo => 'Add to lists';

	/// Toast confirming item was added to list {name}
	///
	/// en: 'Added to “{name: String}”'
	String listAdded({required String name}) => 'Added to “${name}”';

	/// en: 'Back to lists'
	String get listBack => 'Back to lists';

	/// en: 'Color'
	String get listColor => 'Color';

	/// Confirmation prompt before deleting custom list {name}
	///
	/// en: 'Delete “{name: String}”? Its titles will stay in your library.'
	String listConfirmDelete({required String name}) => 'Delete “${name}”? Its titles will stay in your library.';

	/// Confirm button when deleting a custom list
	///
	/// en: 'Delete'
	String get listConfirmDeleteBtn => 'Delete';

	/// en: 'Create list'
	String get listCreate => 'Create list';

	/// en: 'Create your first list'
	String get listCreateFirst => 'Create your first list';

	/// en: 'Delete list'
	String get listDelete => 'Delete list';

	/// en: 'List deleted'
	String get listDeleted => 'List deleted';

	/// en: 'Description'
	String get listDescription => 'Description';

	/// en: 'What is this collection about...'
	String get listDescriptionPlaceholder => 'What is this collection about...';

	/// en: 'Edit list'
	String get listEdit => 'Edit list';

	/// en: 'Icon'
	String get listIcon => 'Icon';

	/// en: 'Could not load lists'
	String get listLoadError => 'Could not load lists';

	/// List card subtitle combining {titles} count and last updated {date}
	///
	/// en: '{titles: String} · Updated {date: String}'
	String listMetaUpdated({required String titles, required String date}) => '${titles} · Updated ${date}';

	late final Translations$views$listModal$en listModal = Translations$views$listModal$en.internal(_root);

	/// en: 'Choose a name and style for your collection.'
	String get listModalHint => 'Choose a name and style for your collection.';

	/// en: 'Name'
	String get listName => 'Name';

	/// en: 'e.g. Favorite Sci-Fi'
	String get listNamePlaceholder => 'e.g. Favorite Sci-Fi';

	/// en: '+ New list'
	String get listNew => '+ New list';

	/// en: 'No lists yet'
	String get listPickerEmpty => 'No lists yet';

	/// en: 'Add to lists'
	String get listPickerTitle => 'Add to lists';

	/// en: 'Remove from list'
	String get listRemoveItem => 'Remove from list';

	/// Toast confirming item was removed from list {name}
	///
	/// en: 'Removed from “{name: String}”'
	String listRemoved({required String name}) => 'Removed from “${name}”';

	/// Subtitle showing how many titles belong to a list ({count})
	///
	/// en: '(one) {{count: num} title} (other) {{count: num} titles} (zero) {0 titles}'
	String listTitles({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} title',
		other: '${count} titles',
		zero: '0 titles',
	);

	/// en: 'Manual list'
	String get listTypeManual => 'Manual list';

	/// en: 'Smart list'
	String get listTypeSmart => 'Smart list';

	/// en: 'Updated'
	String get listUpdated => 'Updated';

	/// en: '+ Create list'
	String get listsCreate => '+ Create list';

	/// en: 'Custom lists are not implemented yet — this section is being prepared.'
	String get listsCreateHint => 'Custom lists are not implemented yet — this section is being prepared.';

	/// en: 'Gather titles into themed collections and come back to them any time.'
	String get listsEmptyHint => 'Gather titles into themed collections and come back to them any time.';

	/// en: 'Create your first collection'
	String get listsEmptyTitle => 'Create your first collection';

	/// en: 'Your own collections will live here: hand-picked watchlists, seasons, favorites and queues.'
	String get listsHint => 'Your own collections will live here: hand-picked watchlists, seasons, favorites and queues.';

	/// en: 'Favorites'
	String get listsPresetFavorites => 'Favorites';

	/// en: 'This season'
	String get listsPresetSeason => 'This season';

	/// en: 'Watchlist'
	String get listsPresetWatchlist => 'Watchlist';

	/// en: 'Lists'
	String get listsTitle => 'Lists';

	/// en: 'No activity records'
	String get noActivity => 'No activity records';

	/// en: 'No activity records for the selected day'
	String get noActivityForDate => 'No activity records for the selected day';

	/// en: 'This TV show has no seasons yet.'
	String get noSeasons => 'This TV show has no seasons yet.';

	/// en: 'Progress:'
	String get progressPrefix => 'Progress:';

	/// en: 'Read:'
	String get readPrefix => 'Read:';

	/// en: 'Reset date'
	String get resetDate => 'Reset date';

	/// en: 'By month'
	String get scaleMonths => 'By month';

	/// en: 'By year'
	String get scaleYears => 'By year';

	/// en: 'Score:'
	String get scorePrefix => 'Score:';

	/// Back button on the Show Seasons view
	///
	/// en: 'Back'
	String get seasonsBack => 'Back';

	/// Page title for the seasons management view of {title}
	///
	/// en: 'Seasons: {title: String}'
	String seasonsOf({required String title}) => 'Seasons: ${title}';

	/// en: 'Smart'
	String get smartBadge => 'Smart';

	/// en: 'Media types'
	String get smartCategories => 'Media types';

	/// en: 'Anime'
	String get smartCategoryAnime => 'Anime';

	/// en: 'Books'
	String get smartCategoryBook => 'Books';

	/// en: 'Games'
	String get smartCategoryGame => 'Games';

	/// en: 'Manga'
	String get smartCategoryManga => 'Manga';

	/// en: 'Movies'
	String get smartCategoryMovie => 'Movies';

	/// en: 'TV Shows'
	String get smartCategoryTvShow => 'TV Shows';

	/// en: 'Studio, director or author'
	String get smartCreator => 'Studio, director or author';

	/// en: 'e.g. Ghibli'
	String get smartCreatorPlaceholder => 'e.g. Ghibli';

	/// en: 'Edit rules'
	String get smartEditRules => 'Edit rules';

	/// en: 'Limit'
	String get smartLimit => 'Limit';

	/// en: 'e.g. 50'
	String get smartLimitPlaceholder => 'e.g. 50';

	/// en: 'Max chapters'
	String get smartMaxChapters => 'Max chapters';

	/// en: 'Max chapters'
	String get smartMaxChaptersPlaceholder => 'Max chapters';

	/// en: 'Max duration (min)'
	String get smartMaxDuration => 'Max duration (min)';

	/// en: 'Max minutes'
	String get smartMaxDurationPlaceholder => 'Max minutes';

	/// en: 'Max episodes'
	String get smartMaxEpisodes => 'Max episodes';

	/// en: 'Max episodes'
	String get smartMaxEpisodesPlaceholder => 'Max episodes';

	/// en: 'Max pages'
	String get smartMaxPages => 'Max pages';

	/// en: 'Max pages'
	String get smartMaxPagesPlaceholder => 'Max pages';

	/// en: 'Min external rating'
	String get smartMinExternalRating => 'Min external rating';

	/// en: 'Min personal score'
	String get smartMinScore => 'Min personal score';

	/// en: 'Only unrated by me'
	String get smartOnlyUnrated => 'Only unrated by me';

	/// en: 'Highly rated, planned (≥ 8.0)'
	String get smartPresetHighRated => 'Highly rated, planned (≥ 8.0)';

	/// en: 'Masterpieces (9–10 ★)'
	String get smartPresetMasterpieces => 'Masterpieces (9–10 ★)';

	/// en: 'Movie night (< 100 min)'
	String get smartPresetMovieNight => 'Movie night (< 100 min)';

	/// en: 'Short anime (≤ 13 ep.)'
	String get smartPresetShortAnime => 'Short anime (≤ 13 ep.)';

	/// en: 'Quick reads (≤ 250 pages)'
	String get smartPresetShortBooks => 'Quick reads (≤ 250 pages)';

	/// en: 'Quick presets'
	String get smartPresets => 'Quick presets';

	/// Live preview badge in the smart-list builder showing matching title count ({n})
	///
	/// en: '(one) {Currently matching: {n: num} title} (other) {Currently matching: {n: num} titles} (zero) {Currently matching: 0 titles}'
	String smartPreviewCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Currently matching: ${n} title',
		other: 'Currently matching: ${n} titles',
		zero: 'Currently matching: 0 titles',
	);

	/// en: 'Announced / Paused'
	String get smartReleaseStatusAnnounced => 'Announced / Paused';

	/// en: 'Any'
	String get smartReleaseStatusAny => 'Any';

	/// en: 'Finished'
	String get smartReleaseStatusFinished => 'Finished';

	/// en: 'Work release status'
	String get smartReleaseStatusLabel => 'Work release status';

	/// en: 'Ongoing (Releasing)'
	String get smartReleaseStatusReleasing => 'Ongoing (Releasing)';

	/// en: 'Period & authorship'
	String get smartSectionPeriod => 'Period & authorship';

	/// en: 'Scores & quality'
	String get smartSectionQuality => 'Scores & quality';

	/// en: 'Library scope'
	String get smartSectionScope => 'Library scope';

	/// en: 'Sort & limit'
	String get smartSectionSort => 'Sort & limit';

	/// en: 'Volumes & limits'
	String get smartSectionVolumes => 'Volumes & limits';

	/// en: 'Ascending'
	String get smartSortAsc => 'Ascending';

	/// en: 'Sort by'
	String get smartSortBy => 'Sort by';

	/// en: 'By date added'
	String get smartSortCreatedAt => 'By date added';

	/// en: 'Descending'
	String get smartSortDesc => 'Descending';

	/// en: 'By ext. rating'
	String get smartSortExternalRating => 'By ext. rating';

	/// en: 'Order'
	String get smartSortOrder => 'Order';

	/// en: 'By year'
	String get smartSortReleaseYear => 'By year';

	/// en: 'By score'
	String get smartSortScore => 'By score';

	/// en: 'Alphabetically'
	String get smartSortTitle => 'Alphabetically';

	/// en: 'Statuses'
	String get smartStatuses => 'Statuses';

	/// en: 'ch.'
	String get smartUnitChapters => 'ch.';

	/// en: 'ep.'
	String get smartUnitEpisodes => 'ep.';

	/// en: 'min'
	String get smartUnitMinutes => 'min';

	/// en: 'pp.'
	String get smartUnitPages => 'pp.';

	/// en: 'Year from'
	String get smartYearFrom => 'Year from';

	/// en: 'Year to'
	String get smartYearTo => 'Year to';

	/// en: 'Status:'
	String get statusPrefix => 'Status:';

	/// en: 'Migrate existing database and covers'
	String get storageMigrate => 'Migrate existing database and covers';

	/// en: 'Where to store data?'
	String get storageTitle => 'Where to store data?';

	/// en: 'Activity'
	String get tabActivity => 'Activity';

	/// en: 'Chronicle'
	String get tabChronicle => 'Chronicle';

	/// en: 'Title added'
	String get titleAdded => 'Title added';

	/// en: 'Title deleted'
	String get titleDeleted => 'Title deleted';

	/// Chronicle section header for completed titles without a date ({count})
	///
	/// en: 'Completed without a date ({count: num})'
	String undatedCompletedTitle({required num count}) => 'Completed without a date (${count})';

	/// Formatted average score chip on a chronicle year group ({score})
	///
	/// en: '★ {score: String}'
	String yearAvgScore({required String score}) => '★ ${score}';

	/// Highlight chip naming the top-rated title of a year ({title})
	///
	/// en: 'Top of the year: {title: String}'
	String yearFavorite({required String title}) => 'Top of the year: ${title}';

	/// Title count badge on a chronicle year group ({count})
	///
	/// en: '(one) {{count: num} title} (other) {{count: num} titles} (zero) {0 titles}'
	String yearSummaryCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} title',
		other: '${count} titles',
		zero: '0 titles',
	);

	/// en: 'In {days: int} d.'
	String calendarInDays({required int days}) => 'In ${days} d.';

	/// en: 'ch.'
	String get calendarChapterUnit => 'ch.';

	/// en: 'ep.'
	String get calendarEpisodeUnit => 'ep.';

	/// en: 'ep.'
	String get calendarSeriesUnit => 'ep.';

	/// en: 'p.'
	String get calendarPageUnit => 'p.';

	/// en: '{count: int} {unit: String} left'
	String calendarBacklogRemaining({required int count, required String unit}) => '${count} ${unit} left';

	/// en: 'Finish first: {title: String}'
	String calendarFinishFirst({required String title}) => 'Finish first: ${title}';

	/// en: 'Release'
	String get calendarRelease => 'Release';

	/// en: 'Ep.'
	String get calendarEpisodeShort => 'Ep.';

	/// en: 'every {days: int} d.'
	String calendarEveryDays({required int days}) => 'every ${days} d.';

	/// en: '≤{count: int} ep.'
	String listMaxEpisodes({required int count}) => '≤${count} ep.';

	/// en: '≤{count: int} min'
	String listMaxDuration({required int count}) => '≤${count} min';

	/// en: '≤{count: int} p.'
	String listMaxPages({required int count}) => '≤${count} p.';

	/// en: '≤{count: int}m'
	String listMaxDurationCompact({required int count}) => '≤${count}m';
}

// Path: createModal.actions
class Translations$createModal$actions$en {
	Translations$createModal$actions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Cancel button on the create/edit media modal
	///
	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// Loading label on the create/edit modal save button
	///
	/// en: 'Saving…'
	String get saving => 'Saving…';

	/// Primary submit button when creating a new media entry
	///
	/// en: 'Add'
	String get submitAdd => 'Add';

	/// Primary submit button when saving changes to an existing media entry
	///
	/// en: 'Save'
	String get submitSave => 'Save';
}

// Path: createModal.altTitlesModule
class Translations$createModal$altTitlesModule$en {
	Translations$createModal$altTitlesModule$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add'
	String get add => 'Add';

	/// Cancel adding an alternative title
	///
	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'No alternative titles yet'
	String get empty => 'No alternative titles yet';

	/// en: 'Title 1 / Title 2'
	String get quickAddPlaceholder => 'Title 1 / Title 2';

	/// Remove an alternative title chip
	///
	/// en: 'Delete'
	String get remove => 'Delete';
}

// Path: createModal.fields
class Translations$createModal$fields$en {
	Translations$createModal$fields$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Alternative titles'
	String get altTitles => 'Alternative titles';

	/// en: 'Author'
	String get author => 'Author';

	late final Translations$createModal$fields$bookFormats$en bookFormats = Translations$createModal$fields$bookFormats$en.internal(_root);

	/// en: 'Cover'
	String get coverUrl => 'Cover';

	/// en: 'Current volume'
	String get currentVolume => 'Current volume';

	/// en: 'Duration (min.)'
	String get durationMinutes => 'Duration (min.)';

	/// en: 'Episodes'
	String get episodes => 'Episodes';

	/// en: 'Finished at'
	String get finishedAt => 'Finished at';

	/// en: 'Format'
	String get format => 'Format';

	/// en: 'Hours'
	String get hoursPlayed => 'Hours';

	/// en: 'Is it anime?'
	String get isAnime => 'Is it anime?';

	/// en: 'Network'
	String get network => 'Network';

	/// en: 'Notes'
	String get notes => 'Notes';

	/// en: 'Platform'
	String get platform => 'Platform';

	/// en: 'Score'
	String get score => 'Score';

	/// en: 'Season'
	String get season => 'Season';

	/// en: 'Started at'
	String get startedAt => 'Started at';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'Chapters'
	String get totalChapters => 'Chapters';

	/// en: 'Pages'
	String get totalPages => 'Pages';

	/// en: 'Volumes'
	String get totalVolumes => 'Volumes';

	/// en: 'Type'
	String get type => 'Type';
}

// Path: createModal.imagesModule
class Translations$createModal$imagesModule$en {
	Translations$createModal$imagesModule$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'File upload and the cover gallery become available after the entry is created'
	String get createModeHint => 'File upload and the cover gallery become available after the entry is created';

	/// en: 'Click or drop images here'
	String get dropHere => 'Click or drop images here';

	/// en: 'https://… (one URL per line)'
	String get multiUrlsPlaceholder => 'https://… (one URL per line)';
}

// Path: createModal.modules
class Translations$createModal$modules$en {
	Translations$createModal$modules$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Alternative titles'
	String get altTitles => 'Alternative titles';

	/// en: 'Basics'
	String get base => 'Basics';

	/// en: 'Category'
	String get category => 'Category';

	/// en: 'Covers & images'
	String get images => 'Covers & images';

	/// en: 'Basics & category'
	String get main => 'Basics & category';

	/// en: 'Notes'
	String get notes => 'Notes';

	/// en: 'Quotes & highlights'
	String get quotes => 'Quotes & highlights';
}

// Path: createModal.placeholders
class Translations$createModal$placeholders$en {
	Translations$createModal$placeholders$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Author'
	String get author => 'Author';

	/// en: 'Streaming service or TV channel'
	String get network => 'Streaming service or TV channel';

	/// en: 'Personal notes'
	String get notes => 'Personal notes';

	/// en: 'PC, PlayStation, Switch'
	String get platform => 'PC, PlayStation, Switch';

	/// en: 'Season title'
	String get season => 'Season title';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'For example, The Witcher 3'
	String get title => 'For example, The Witcher 3';
}

// Path: createModal.validation
class Translations$createModal$validation$en {
	Translations$createModal$validation$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cover: an http(s) link or a local path, e.g. /media-assets/...'
	String get coverUrlInvalid => 'Cover: an http(s) link or a local path, e.g. /media-assets/...';

	/// en: 'Please provide a title.'
	String get titleRequired => 'Please provide a title.';
}

// Path: createModal.workspaceWindow
class Translations$createModal$workspaceWindow$en {
	Translations$createModal$workspaceWindow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Collapse an expanded edit module window
	///
	/// en: 'Collapse'
	String get collapse => 'Collapse';

	/// Expand a docked edit module window
	///
	/// en: 'Expand'
	String get expand => 'Expand';
}

// Path: detail.activityModal
class Translations$detail$activityModal$en {
	Translations$detail$activityModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Close button in media activity history modal
	///
	/// en: 'Close'
	String get close => 'Close';

	/// Confirm button when deleting an activity log entry
	///
	/// en: 'Delete'
	String get deleteConfirmBtn => 'Delete';

	/// Label before date picker in activity modal
	///
	/// en: 'Filter by date:'
	String get filterByDateLabel => 'Filter by date:';
}

// Path: detail.formats
class Translations$detail$formats$en {
	Translations$detail$formats$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Manga'
	String get manga => 'Manga';

	/// en: 'Movie'
	String get movie => 'Movie';

	/// en: 'Music Video'
	String get music => 'Music Video';

	/// en: 'Light Novel'
	String get novel => 'Light Novel';

	/// en: 'ONA'
	String get ona => 'ONA';

	/// en: 'One-shot'
	String get oneShot => 'One-shot';

	/// en: 'OVA'
	String get ova => 'OVA';

	/// en: 'Special'
	String get special => 'Special';

	/// en: 'TV Series'
	String get tv => 'TV Series';
}

// Path: detail.gameAchievements
class Translations$detail$gameAchievements$en {
	Translations$detail$gameAchievements$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Achievements'
	String get title => 'Achievements';

	/// en: '{title: String}, Unlocked: {count: String}'
	String unlockedCountLabel({required String title, required String count}) => '${title}, Unlocked: ${count}';

	/// en: '{title: String}, Total achievements: {count: String}'
	String totalCountLabel({required String title, required String count}) => '${title}, Total achievements: ${count}';

	/// en: 'Search achievements by name and description...'
	String get searchPlaceholder => 'Search achievements by name and description...';

	/// en: 'No achievements found'
	String get noResults => 'No achievements found';

	/// en: 'Achievements not loaded. Refresh metadata to fetch them.'
	String get notLoaded => 'Achievements not loaded. Refresh metadata to fetch them.';

	/// en: 'Clear all'
	String get clearAll => 'Clear all';

	/// en: 'Clear all achievements'
	String get clearAllTooltip => 'Clear all achievements';

	/// en: 'Mark all'
	String get markAll => 'Mark all';

	/// en: 'Mark all achievements'
	String get markAllTooltip => 'Mark all achievements';

	/// en: 'Sync'
	String get sync => 'Sync';

	/// en: 'Sync achievements from Steam'
	String get syncTooltip => 'Sync achievements from Steam';

	/// en: 'Steam achievements synced'
	String get syncSuccess => 'Steam achievements synced';

	/// en: 'Could not sync Steam achievements'
	String get syncFailed => 'Could not sync Steam achievements';

	/// en: 'Sync from Steam to load achievements.'
	String get syncNotLoaded => 'Sync from Steam to load achievements.';

	/// en: 'This game has no achievements on Steam.'
	String get syncEmpty => 'This game has no achievements on Steam.';

	/// en: 'Unlocked (click to lock)'
	String get unlockedTooltip => 'Unlocked (click to lock)';

	/// en: 'Locked (click to unlock)'
	String get lockedTooltip => 'Locked (click to unlock)';

	/// en: 'Page {page: int} of {totalPages: int} (showing {visible: int} of {total: int} achievements)'
	String pageSummary({required int page, required int totalPages, required int visible, required int total}) => 'Page ${page} of ${totalPages} (showing ${visible} of ${total} achievements)';

	/// en: 'Prev'
	String get previousPage => 'Prev';

	/// en: 'Next'
	String get nextPage => 'Next';
}

// Path: detail.mangaFormats
class Translations$detail$mangaFormats$en {
	Translations$detail$mangaFormats$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Light Novel'
	String get light_novel => 'Light Novel';

	/// en: 'Manga'
	String get manga => 'Manga';

	/// en: 'Manhua'
	String get manhua => 'Manhua';

	/// en: 'Manhwa'
	String get manhwa => 'Manhwa';

	/// en: 'Novel'
	String get novel => 'Novel';

	/// en: 'Oel manga'
	String get oel => 'Oel manga';

	/// en: 'Web Novel'
	String get web_novel => 'Web Novel';
}

// Path: detail.previewModal
class Translations$detail$previewModal$en {
	Translations$detail$previewModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add to library'
	String get addToLibrary => 'Add to library';

	/// en: 'Adding…'
	String get addingToLibrary => 'Adding…';

	/// en: 'Author'
	String get author => 'Author';

	/// Chapter count badge in the external search preview modal ({count})
	///
	/// en: 'Chapters: {count: num}'
	String chaptersCount({required num count}) => 'Chapters: ${count}';

	/// Close button in external detail preview modal
	///
	/// en: 'Close'
	String get close => 'Close';

	/// en: 'Count'
	String get count => 'Count';

	/// en: 'Description'
	String get description => 'Description';

	/// Episode count badge in the external search preview modal ({count})
	///
	/// en: 'Episodes: {count: num}'
	String episodesCount({required num count}) => 'Episodes: ${count}';

	/// Expandable episode list header with total count ({count})
	///
	/// en: 'Episode list ({count: num})'
	String episodesList({required num count}) => 'Episode list (${count})';

	/// en: 'Initial status'
	String get initialStatus => 'Initial status';

	/// Field label before initial status selector
	///
	/// en: 'Initial status:'
	String get initialStatusLabel => 'Initial status:';

	/// en: 'No data'
	String get noData => 'No data';

	/// en: 'No description available'
	String get noDescription => 'No description available';

	/// en: 'Rating: No data'
	String get noRatings => 'Rating: No data';

	/// en: 'Platform'
	String get platform => 'Platform';

	/// en: 'Studio / Network'
	String get studio => 'Studio / Network';

	/// en: 'Year'
	String get year => 'Year';
}

// Path: detail.relatedPreview
class Translations$detail$relatedPreview$en {
	Translations$detail$relatedPreview$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Close button in related media preview modal
	///
	/// en: 'Close'
	String get close => 'Close';
}

// Path: detail.relations
class Translations$detail$relations$en {
	Translations$detail$relations$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Adaptation'
	String get adaptation => 'Adaptation';

	/// en: 'Alternative'
	String get alternative => 'Alternative';

	/// en: 'Special'
	String get character => 'Special';

	/// en: 'Related'
	String get other => 'Related';

	/// en: 'Prequel'
	String get prequel => 'Prequel';

	/// en: 'Sequel'
	String get sequel => 'Sequel';

	/// en: 'Side Story'
	String get sideStory => 'Side Story';

	/// en: 'Spin-off'
	String get spinOff => 'Spin-off';

	/// en: 'Recap'
	String get summary => 'Recap';
}

// Path: detail.releaseStatuses
class Translations$detail$releaseStatuses$en {
	Translations$detail$releaseStatuses$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cancelled'
	String get cancelled => 'Cancelled';

	/// en: 'Finished'
	String get finished => 'Finished';

	/// en: 'On Hiatus'
	String get hiatus => 'On Hiatus';

	/// en: 'Not Yet Released'
	String get notYetReleased => 'Not Yet Released';

	/// en: 'Releasing'
	String get releasing => 'Releasing';
}

// Path: dropReason.reasons
class Translations$dropReason$reasons$en {
	Translations$dropReason$reasons$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Abandoned / On hiatus'
	String get abandoned => 'Abandoned / On hiatus';

	/// en: 'Annoying characters / Cliches'
	String get annoying_characters => 'Annoying characters / Cliches';

	/// en: 'Art downgrade'
	String get art_downgrade => 'Art downgrade';

	/// en: 'Bugs / Poor optimization'
	String get bad_perf => 'Bugs / Poor optimization';

	/// en: 'Disappointing plot / Ruined ending'
	String get bad_plot => 'Disappointing plot / Ruined ending';

	/// en: 'Terrible / Machine translation'
	String get bad_translation => 'Terrible / Machine translation';

	/// en: 'Boring / Dragged out'
	String get boring => 'Boring / Dragged out';

	/// en: 'Fillers / Padding'
	String get fillers => 'Fillers / Padding';

	/// en: 'Tiresome grind / Repetitive'
	String get grind => 'Tiresome grind / Repetitive';

	/// en: 'Lost interest / Grew cold'
	String get lost_interest => 'Lost interest / Grew cold';

	/// en: 'No time / Burnout'
	String get no_time => 'No time / Burnout';

	/// en: 'Other reason'
	String get other => 'Other reason';

	/// en: 'Too hard / Unbeatable'
	String get too_hard => 'Too hard / Unbeatable';

	/// en: 'Not specified'
	String get unspecified => 'Not specified';
}

// Path: goals.modal
class Translations$goals$modal$en {
	Translations$goals$modal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Everything'
	String get categoryAll => 'Everything';

	/// en: 'Category'
	String get categoryField => 'Category';

	/// en: 'Create goal'
	String get create => 'Create goal';

	/// en: 'Failed to create the goal'
	String get createFailed => 'Failed to create the goal';

	/// en: 'New goal'
	String get createTitle => 'New goal';

	/// en: 'Custom goal'
	String get customTab => 'Custom goal';

	/// en: 'Description (optional)'
	String get descriptionField => 'Description (optional)';

	/// en: 'Icon'
	String get iconField => 'Icon';

	/// en: 'Target count'
	String get targetField => 'Target count';

	/// Quick goal template title: watch {n} anime
	///
	/// en: '(one) {Watch {n: num} anime} (other) {Watch {n: num} anime}'
	String templateAnime({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Watch ${n} anime',
		other: 'Watch ${n} anime',
	);

	/// Quick goal template title: read {n} books
	///
	/// en: '(one) {Read {n: num} book} (other) {Read {n: num} books}'
	String templateBooks({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Read ${n} book',
		other: 'Read ${n} books',
	);

	/// Quick goal template title: finish {n} games
	///
	/// en: '(one) {Finish {n: num} game} (other) {Finish {n: num} games}'
	String templateGames({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Finish ${n} game',
		other: 'Finish ${n} games',
	);

	/// Quick goal template title: watch {n} pre-2000 movies
	///
	/// en: '(one) {Retro marathon: {n: num} pre-2000 movie} (other) {Retro marathon: {n: num} pre-2000 movies}'
	String templateRetro({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Retro marathon: ${n} pre-2000 movie',
		other: 'Retro marathon: ${n} pre-2000 movies',
	);

	/// en: 'Quick templates'
	String get templatesTab => 'Quick templates';

	/// en: 'Title'
	String get titleField => 'Title';

	/// en: 'Year'
	String get yearField => 'Year';
}

// Path: importModal.mangalibAuth
class Translations$importModal$mangalibAuth$en {
	Translations$importModal$mangalibAuth$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Failed to open the MangaLib auth window'
	String get authFailed => 'Failed to open the MangaLib auth window';

	/// en: 'If you just logged in on the site, wait 10–15 seconds or refresh the tab in Zen Browser so the browser saves the session to disk.'
	String get browserTimingHint => 'If you just logged in on the site, wait 10–15 seconds or refresh the tab in Zen Browser so the browser saves the session to disk.';

	/// en: 'Checking the saved token…'
	String get checking => 'Checking the saved token…';

	/// en: 'Account connected'
	String get connected => 'Account connected';

	/// Badge showing the connected SocialLib profile id ({id})
	///
	/// en: 'Profile {id: String}'
	String connectedAs({required String id}) => 'Profile ${id}';

	/// en: 'MangaLib connected successfully!'
	String get connectedToast => 'MangaLib connected successfully!';

	/// Connected SocialLib status line including user {id}
	///
	/// en: 'Account connected · ID: {id: String}'
	String connectedWithId({required String id}) => 'Account connected · ID: ${id}';

	/// en: 'Detect session'
	String get detectButton => 'Detect session';

	/// en: 'Failed to scan browser profiles'
	String get detectFailedToast => 'Failed to scan browser profiles';

	/// en: 'Detect session from browser'
	String get detectFromBrowser => 'Detect session from browser';

	/// en: 'We pick up the session from Zen Browser, Firefox or Chromium — the token never leaves this device.'
	String get detectHint => 'We pick up the session from Zen Browser, Firefox or Chromium — the token never leaves this device.';

	/// en: 'No session found. Sign in at lib.social and try again'
	String get detectNotFound => 'No session found. Sign in at lib.social and try again';

	/// en: 'MangaLib (SocialLib) authorization'
	String get detectTitle => 'MangaLib (SocialLib) authorization';

	/// en: 'MangaLib account disconnected'
	String get disconnectedToast => 'MangaLib account disconnected';

	/// en: 'Enter another ID / URL'
	String get enterOtherId => 'Enter another ID / URL';

	/// en: 'Import bookmarks'
	String get importNow => 'Import bookmarks';

	/// en: 'Sign in'
	String get loginShort => 'Sign in';

	/// en: 'Sign out'
	String get logout => 'Sign out';

	/// en: 'SocialLib bearer token (eyJ…)'
	String get manualTokenPlaceholder => 'SocialLib bearer token (eyJ…)';

	/// en: 'Save token'
	String get manualTokenSave => 'Save token';

	/// en: 'Enter a token manually'
	String get manualTokenTitle => 'Enter a token manually';

	/// en: 'Token already saved — bookmarks are fetched directly from the SocialLib API with no browser or Cloudflare.'
	String get oneClickHint => 'Token already saved — bookmarks are fetched directly from the SocialLib API with no browser or Cloudflare.';

	/// en: 'Sign in at lib.social'
	String get openLoginPage => 'Sign in at lib.social';

	/// en: 'MangaLib user ID or profile URL'
	String get profileInputLabel => 'MangaLib user ID or profile URL';

	/// en: 'e.g. 123456 or https://mangalib.me/ru/users/123456'
	String get profileInputPlaceholder => 'e.g. 123456 or https://mangalib.me/ru/users/123456';

	/// en: 'Switch account'
	String get reconnect => 'Switch account';

	/// en: 'Refresh session'
	String get refreshSession => 'Refresh session';

	/// en: 'Failed to save the MangaLib token'
	String get saveFailed => 'Failed to save the MangaLib token';

	/// en: 'SocialLib session active'
	String get sessionActive => 'SocialLib session active';

	/// en: 'Token connected. Select sites and folders below and click "Start import".'
	String get sessionReadyHint => 'Token connected. Select sites and folders below and click "Start import".';

	/// en: 'Enter a User ID or profile URL for SocialLib.'
	String get userIdRequired => 'Enter a User ID or profile URL for SocialLib.';
}

// Path: importModal.preview
class Translations$importModal$preview$en {
	Translations$importModal$preview$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Import Preview'
	String get title => 'Import Preview';

	/// en: 'Review parsed items and choose which titles to add to your library'
	String get subtitle => 'Review parsed items and choose which titles to add to your library';

	/// en: 'Found: {count: num}'
	String foundLabel({required num count}) => 'Found: ${count}';

	/// en: 'Selected to import: {count: num}'
	String selectedLabel({required num count}) => 'Selected to import: ${count}';

	/// en: 'Already in library: {count: num}'
	String existingLabel({required num count}) => 'Already in library: ${count}';

	/// en: 'All ({count: num})'
	String allChip({required num count}) => 'All (${count})';

	/// en: 'All sites'
	String get allSitesChip => 'All sites';

	/// en: 'Search by title, original title, or author…'
	String get searchPlaceholder => 'Search by title, original title, or author…';

	/// en: 'Select all visible'
	String get selectAllVisible => 'Select all visible';

	/// en: 'Deselect all visible'
	String get deselectAllVisible => 'Deselect all visible';

	/// en: 'Uncheck existing library items'
	String get uncheckExisting => 'Uncheck existing library items';

	/// en: 'Already in library'
	String get alreadyInLibrary => 'Already in library';

	/// en: 'Already in library: «{title: String}»'
	String alreadyInLibraryNamed({required String title}) => 'Already in library: «${title}»';

	/// en: 'New ({count: num})'
	String newFilterChip({required num count}) => 'New (${count})';

	/// en: 'Already in library ({count: num})'
	String existingFilterChip({required num count}) => 'Already in library (${count})';

	/// en: 'Need review ({count: num})'
	String clarifyFilterChip({required num count}) => 'Need review (${count})';

	/// en: 'Possible duplicate'
	String get probableDuplicateBadge => 'Possible duplicate';

	/// en: 'Import:'
	String get importSideLabel => 'Import:';

	/// en: 'In library:'
	String get librarySideLabel => 'In library:';

	/// en: 'Merge'
	String get actionMerge => 'Merge';

	/// en: 'Send to review'
	String get actionClarify => 'Send to review';

	/// en: 'Add separately'
	String get actionCreateNew => 'Add separately';

	/// en: 'Skip'
	String get actionSkip => 'Skip';

	/// en: '{percent: num}% match'
	String matchPercentBadge({required num percent}) => '${percent}% match';

	/// en: 'Score: {score: num}'
	String ratingLabel({required num score}) => 'Score: ${score}';

	/// en: 'No titles match the current filters'
	String get emptyFilter => 'No titles match the current filters';

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Import selected ({count: num})'
	String commitButton({required num count}) => 'Import selected (${count})';

	/// en: 'Importing...'
	String get committing => 'Importing...';

	/// en: 'Select all'
	String get presetAll => 'Select all';

	/// en: 'None'
	String get presetNone => 'None';

	/// en: 'Only completed'
	String get presetOnlyCompletedGame => 'Only completed';

	/// en: 'Only watched'
	String get presetOnlyCompletedVideo => 'Only watched';

	/// en: 'Only read'
	String get presetOnlyCompletedReading => 'Only read';

	/// en: 'Only completed'
	String get presetOnlyCompletedMixed => 'Only completed';

	/// en: '«Completed» is checked by default. Add the rest manually.'
	String get hintOnlyCompletedGame => '«Completed» is checked by default. Add the rest manually.';

	/// en: '«Watched» is checked by default. Add the rest manually.'
	String get hintOnlyCompletedVideo => '«Watched» is checked by default. Add the rest manually.';

	/// en: '«Read» is checked by default. Add the rest manually.'
	String get hintOnlyCompletedReading => '«Read» is checked by default. Add the rest manually.';

	/// en: 'Completed titles are checked by default. Add the rest manually.'
	String get hintOnlyCompletedMixed => 'Completed titles are checked by default. Add the rest manually.';

	late final Translations$importModal$preview$statuses$en statuses = Translations$importModal$preview$statuses$en.internal(_root);

	/// en: 'List'
	String get unnamedList => 'List';

	/// en: '{hours: String} h'
	String hoursShort({required String hours}) => '${hours} h';

	/// en: 'Not started'
	String get notStarted => 'Not started';

	/// en: 'Ch.'
	String get chapterPrefix => 'Ch.';

	/// en: 'Ep.'
	String get episodePrefix => 'Ep.';

	/// en: '{unit: String} {count: int} of {total: int}'
	String progressOfTotal({required String unit, required int count, required int total}) => '${unit} ${count} of ${total}';

	/// en: '{visible: int} in list · {selected: int} selected'
	String visibleSelectionSummary({required int visible, required int selected}) => '${visible} in list · ${selected} selected';

	/// en: 'Status: {status: String}'
	String statusFilter({required String status}) => 'Status: ${status}';

	/// en: 'Site: {site: String}'
	String siteFilter({required String site}) => 'Site: ${site}';

	/// en: 'Default'
	String get sortDefault => 'Default';

	/// en: 'Title A–Z'
	String get sortTitle => 'Title A–Z';

	/// en: 'Site'
	String get sortSite => 'Site';

	/// en: 'Nothing found.'
	String get nothingFound => 'Nothing found.';

	/// en: 'Clear filters'
	String get clearFilters => 'Clear filters';

	/// en: 'Choose what to move into your library. You can change statuses before importing.'
	String get importInstructions => 'Choose what to move into your library. You can change statuses before importing.';

	/// en: 'Found'
	String get foundCaption => 'Found';

	/// en: 'Selected'
	String get selectedCaption => 'Selected';

	/// en: 'Search by title or original title'
	String get searchTitleOrOriginal => 'Search by title or original title';

	/// en: 'All sites ({count: int})'
	String allSitesCount({required int count}) => 'All sites (${count})';

	/// en: 'All'
	String get filterAll => 'All';

	/// en: 'Only new'
	String get filterOnlyNew => 'Only new';

	/// en: 'Needs review'
	String get filterNeedsReview => 'Needs review';

	/// en: '⚠ Removed titles will be added as “{status: String}”'
	String removedWarning({required String status}) => '⚠ Removed titles will be added as “${status}”';

	/// en: '(one) {Importing… {count: num} title} (other) {Importing… {count: num} titles}'
	String importingCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: 'Importing… ${count} title',
		other: 'Importing… ${count} titles',
	);

	/// en: 'Nothing selected'
	String get nothingSelected => 'Nothing selected';

	/// en: '(one) {{count: num} title will be added} (other) {{count: num} titles will be added}'
	String willImportCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} title will be added',
		other: '${count} titles will be added',
	);

	/// en: 'Select groups on the left or titles on the right'
	String get selectGroupsOrTitles => 'Select groups on the left or titles on the right';

	/// en: 'Import ({count: int})'
	String importCountButton({required int count}) => 'Import (${count})';

	/// en: 'Quick actions'
	String get quickActions => 'Quick actions';

	/// en: 'ch.'
	String get chapterUnit => 'ch.';

	/// en: 'ep.'
	String get episodeUnit => 'ep.';
}

// Path: mediaDetailUi.bookEdition
class Translations$mediaDetailUi$bookEdition$en {
	Translations$mediaDetailUi$bookEdition$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Publication'
	String get heading => 'Publication';

	/// en: 'Publisher'
	String get publisher => 'Publisher';

	/// en: 'Total pages'
	String get totalPages => 'Total pages';

	/// en: '{count: int} pages'
	String pageCount({required int count}) => '${count} pages';

	/// en: 'Published'
	String get published => 'Published';

	/// en: 'Language'
	String get language => 'Language';

	/// en: 'E-book / Print'
	String get defaultFormat => 'E-book / Print';

	/// en: 'Copy ISBN'
	String get copyIsbn => 'Copy ISBN';

	/// en: 'ISBN copied to clipboard'
	String get isbnCopied => 'ISBN copied to clipboard';

	/// en: 'Copied'
	String get copied => 'Copied';

	/// en: 'Copy'
	String get copy => 'Copy';
}

// Path: mediaDetailUi.movieStatus
class Translations$mediaDetailUi$movieStatus$en {
	Translations$mediaDetailUi$movieStatus$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Runtime & Status'
	String get heading => 'Runtime & Status';

	/// en: '{minutes: int} min.'
	String minutes({required int minutes}) => '${minutes} min.';

	/// en: '~{hours: int}h {minutes: int}m'
	String approximateRuntime({required int hours, required int minutes}) => '~${hours}h ${minutes}m';

	/// en: 'Quick status change'
	String get quickChange => 'Quick status change';

	/// en: 'Watched on:'
	String get watchedOn => 'Watched on:';
}

// Path: mediaDetailUi.relations
class Translations$mediaDetailUi$relations$en {
	Translations$mediaDetailUi$relations$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Choose a source'
	String get chooseSource => 'Choose a source';

	/// en: 'Load related'
	String get loadRelated => 'Load related';

	/// en: 'Get recommendations'
	String get loadRecommendations => 'Get recommendations';

	/// en: 'Related source'
	String get relatedSource => 'Related source';

	/// en: 'Source: {name: String}'
	String sourceValue({required String name}) => 'Source: ${name}';

	/// en: 'Try again'
	String get retry => 'Try again';

	/// en: 'No related titles found.'
	String get empty => 'No related titles found.';

	/// en: 'Go online to load related titles.'
	String get offline => 'Go online to load related titles.';

	/// en: 'No enabled source provides related titles for this work.'
	String get unavailable => 'No enabled source provides related titles for this work.';
}

// Path: mediaDetailUi.relink
class Translations$mediaDetailUi$relink$en {
	Translations$mediaDetailUi$relink$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Find the same title in another provider and attach it to this record.'
	String get hint => 'Find the same title in another provider and attach it to this record.';

	/// en: 'Title name…'
	String get titlePlaceholder => 'Title name…';

	/// en: 'Search in provider'
	String get searchProvider => 'Search in provider';

	/// en: 'Current source'
	String get currentSource => 'Current source';

	/// en: 'Type at least 2 characters.'
	String get tooShort => 'Type at least 2 characters.';

	/// en: 'Nothing found. Try another title.'
	String get empty => 'Nothing found. Try another title.';

	/// en: 'Link'
	String get link => 'Link';
}

// Path: mediaDetailUi.fillMissing
class Translations$mediaDetailUi$fillMissing$en {
	Translations$mediaDetailUi$fillMissing$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cover'
	String get cover => 'Cover';

	/// en: 'found'
	String get found => 'found';

	/// en: 'Release Date'
	String get release => 'Release Date';

	/// en: 'End Date'
	String get end => 'End Date';

	/// en: 'Duration'
	String get duration => 'Duration';

	/// en: '{minutes: int} min'
	String minutes({required int minutes}) => '${minutes} min';

	/// en: 'Page Count'
	String get pageCount => 'Page Count';

	/// en: '{count: int} p.'
	String pages({required int count}) => '${count} p.';

	/// en: 'Chapter Count'
	String get chapterCount => 'Chapter Count';

	/// en: '{count: int} ch.'
	String chapters({required int count}) => '${count} ch.';

	/// en: 'Cast'
	String get cast => 'Cast';

	/// en: 'Preview missing fields'
	String get preview => 'Preview missing fields';

	/// en: 'Checking source...'
	String get checking => 'Checking source...';

	/// en: '✓ All main fields are already filled.'
	String get allFilled => '✓ All main fields are already filled.';

	/// en: 'no data in source'
	String get noSourceData => 'no data in source';

	/// en: 'will fill'
	String get willFill => 'will fill';
}

// Path: mediaDetailUi.creator
class Translations$mediaDetailUi$creator$en {
	Translations$mediaDetailUi$creator$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Average score: {score: String}'
	String averageScore({required String score}) => 'Average score: ${score}';

	/// en: 'Search other works'
	String get searchOtherWorks => 'Search other works';

	/// en: 'In your library:'
	String get inLibrary => 'In your library:';

	/// en: 'Completed:'
	String get completed => 'Completed:';
}

// Path: searchModal.actions
class Translations$searchModal$actions$en {
	Translations$searchModal$actions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Button on search result card to add title to library
	///
	/// en: 'Add'
	String get addToLibrary => 'Add';

	/// Loading label while adding search result to library
	///
	/// en: 'Adding…'
	String get addingToLibrary => 'Adding…';
}

// Path: searchModal.countUnits
class Translations$searchModal$countUnits$en {
	Translations$searchModal$countUnits$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'ep.'
	String get anime => 'ep.';

	/// en: 'pp.'
	String get book => 'pp.';

	/// en: 'h'
	String get game => 'h';

	/// en: 'ch.'
	String get manga => 'ch.';

	/// en: 'min'
	String get movie => 'min';

	/// en: 'ep.'
	String get tvshow => 'ep.';
}

// Path: settingsModal.apiTokens
class Translations$settingsModal$apiTokens$en {
	Translations$settingsModal$apiTokens$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'All endpoints'
	String get badgeAllEndpoints => 'All endpoints';

	/// Badge showing excluded endpoint scopes ({scopes})
	///
	/// en: 'Except: {scopes: String}'
	String badgeExceptPrefix({required String scopes}) => 'Except: ${scopes}';

	/// en: 'Full access'
	String get badgeFullAccess => 'Full access';

	/// en: 'No operations'
	String get badgeNoOps => 'No operations';

	/// Badge showing allowed endpoint scopes ({scopes})
	///
	/// en: 'Only: {scopes: String}'
	String badgeOnlyPrefix({required String scopes}) => 'Only: ${scopes}';

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'I've saved the token'
	String get closeModal => 'I\'ve saved the token';

	/// en: 'Copied!'
	String get copied => 'Copied!';

	/// en: 'Copy'
	String get copyToken => 'Copy';

	/// en: 'Generate new token'
	String get createButton => 'Generate new token';

	/// en: 'Created'
	String get created => 'Created';

	/// API token creation date metadata ({date})
	///
	/// en: 'Created: {date: String}'
	String createdAtValue({required String date}) => 'Created: ${date}';

	/// en: 'Token created successfully'
	String get createdToast => 'Token created successfully';

	/// en: 'Use tokens for integration with Home Assistant, Telegram bots, automation scripts, and external apps.'
	String get description => 'Use tokens for integration with Home Assistant, Telegram bots, automation scripts, and external apps.';

	/// en: 'API Documentation (/api/docs)'
	String get docsButton => 'API Documentation (/api/docs)';

	/// en: 'Edit permissions'
	String get editButton => 'Edit permissions';

	/// en: 'Configure Token Permissions'
	String get editModalTitle => 'Configure Token Permissions';

	/// en: 'You don't have any active API tokens yet'
	String get emptyState => 'You don\'t have any active API tokens yet';

	/// en: 'Endpoint Access'
	String get endpointRuleLabel => 'Endpoint Access';

	/// en: 'Expires'
	String get expiresAt => 'Expires';

	/// API token expiration date metadata ({date})
	///
	/// en: 'Expires: {date: String}'
	String expiresAtValue({required String date}) => 'Expires: ${date}';

	/// en: 'Expiration (days, optional)'
	String get expiresInDaysLabel => 'Expiration (days, optional)';

	/// en: 'No expiration'
	String get expiresInDaysPlaceholder => 'No expiration';

	/// en: 'Generate'
	String get generateSubmit => 'Generate';

	/// en: 'Generating...'
	String get generating => 'Generating...';

	/// en: 'Last used'
	String get lastUsed => 'Last used';

	/// API token last-used date metadata ({date})
	///
	/// en: 'Last used: {date: String}'
	String lastUsedValue({required String date}) => 'Last used: ${date}';

	/// en: 'New Access Token'
	String get modalTitle => 'New Access Token';

	/// en: 'Token Name'
	String get nameLabel => 'Token Name';

	/// en: 'e.g. Home Assistant in living room'
	String get namePlaceholder => 'e.g. Home Assistant in living room';

	/// en: 'Never'
	String get neverExpires => 'Never';

	/// en: 'Never'
	String get neverUsed => 'Never';

	/// en: 'Delete (DELETE)'
	String get opDelete => 'Delete (DELETE)';

	/// en: 'Delete'
	String get opDeleteShort => 'Delete';

	/// en: 'Read (GET)'
	String get opRead => 'Read (GET)';

	/// en: 'Read'
	String get opReadShort => 'Read';

	/// en: 'Write & Edit (POST / PUT / PATCH)'
	String get opWrite => 'Write & Edit (POST / PUT / PATCH)';

	/// en: 'Write'
	String get opWriteShort => 'Write';

	/// en: 'Allowed Operations'
	String get operationsLabel => 'Allowed Operations';

	/// en: 'Controls which network connections require an Authorization or X-Api-Key token.'
	String get policyDescription => 'Controls which network connections require an Authorization or X-Api-Key token.';

	late final Translations$settingsModal$apiTokens$policyModes$en policyModes = Translations$settingsModal$apiTokens$policyModes$en.internal(_root);

	/// en: 'Access policy updated'
	String get policySavedToast => 'Access policy updated';

	/// en: 'Token Check Mode (Require Token)'
	String get policyTitle => 'Token Check Mode (Require Token)';

	/// en: 'Revoke'
	String get revokeButton => 'Revoke';

	/// en: 'All applications using this token will instantly lose access.'
	String get revokeConfirmText => 'All applications using this token will instantly lose access.';

	/// en: 'Revoke token?'
	String get revokeConfirmTitle => 'Revoke token?';

	/// en: 'Token revoked successfully'
	String get revokedToast => 'Token revoked successfully';

	/// en: 'Revoking...'
	String get revoking => 'Revoking...';

	/// en: 'All sections'
	String get ruleAll => 'All sections';

	/// en: 'Selected only'
	String get ruleAllowList => 'Selected only';

	/// en: 'All except selected'
	String get ruleDenyList => 'All except selected';

	/// en: 'Save permissions'
	String get saveChanges => 'Save permissions';

	/// en: 'Saving...'
	String get savingChanges => 'Saving...';

	late final Translations$settingsModal$apiTokens$scopes$en scopes = Translations$settingsModal$apiTokens$scopes$en.internal(_root);

	/// en: 'API Sections'
	String get scopesLabel => 'API Sections';

	/// en: 'Select at least one API section.'
	String get scopesValidationError => 'Select at least one API section.';

	/// en: 'Create token and bind to profile'
	String get selfLockoutAutoCreateButton => 'Create token and bind to profile';

	/// en: 'Token created and bound to active profile'
	String get selfLockoutBoundToast => 'Token created and bound to active profile';

	/// en: 'Enable without binding'
	String get selfLockoutConfirmOnlyButton => 'Enable without binding';

	/// en: 'The current connection profile does not have an API token yet. Enabling "Always" without a token will lock the UI out until a token is entered manually.'
	String get selfLockoutDesc => 'The current connection profile does not have an API token yet. Enabling "Always" without a token will lock the UI out until a token is entered manually.';

	/// en: 'No API token in active profile'
	String get selfLockoutTitle => 'No API token in active profile';

	/// en: 'API & Access'
	String get title => 'API & Access';

	/// en: 'Token permissions updated'
	String get updatedToast => 'Token permissions updated';

	/// en: 'Be sure to copy this token now. For security reasons, you will never be able to see it again!'
	String get warningText => 'Be sure to copy this token now. For security reasons, you will never be able to see it again!';

	/// en: 'Warning!'
	String get warningTitle => 'Warning!';

	/// en: 'Enter a valid number of days (a positive whole number).'
	String get invalidExpirationDays => 'Enter a valid number of days (a positive whole number).';
}

// Path: settingsModal.appearance
class Translations$settingsModal$appearance$en {
	Translations$settingsModal$appearance$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Blur covers by source'
	String get blurredCoverSources => 'Blur covers by source';

	/// en: 'Covers from selected sources blur automatically. Right-click a cover to change the setting for that title.'
	String get blurredCoverSourcesDescription => 'Covers from selected sources blur automatically. Right-click a cover to change the setting for that title.';

	late final Translations$settingsModal$appearance$coverBlurPicker$en coverBlurPicker = Translations$settingsModal$appearance$coverBlurPicker$en.internal(_root);

	/// en: 'Quotes and notes'
	String get quotesNotesTitle => 'Quotes and notes';

	/// en: 'Stacked'
	String get quotesNotesStacked => 'Stacked';

	/// en: 'Side by side'
	String get quotesNotesSideBySide => 'Side by side';

	/// en: 'Choose sources'
	String get editBlurredCoverSources => 'Choose sources';

	/// en: 'Choose the primary color palette and interface accents'
	String get accentColorDescription => 'Choose the primary color palette and interface accents';

	/// en: 'Accent color'
	String get accentColorTitle => 'Accent color';

	/// en: 'Choose the icon for the app window or browser tab'
	String get appIconDescription => 'Choose the icon for the app window or browser tab';

	/// en: 'App Icon'
	String get appIconTitle => 'App Icon';

	/// en: 'Coming soon'
	String get comingSoon => 'Coming soon';

	/// en: 'Personalize interface styling and app appearance'
	String get description => 'Personalize interface styling and app appearance';

	/// en: 'Alternative design style'
	String get iconAltDescription => 'Alternative design style';

	/// en: 'Alternative'
	String get iconAltTitle => 'Alternative';

	/// en: 'Classic signature icon'
	String get iconDefaultDescription => 'Classic signature icon';

	/// en: 'Default (Tsundoku)'
	String get iconDefaultTitle => 'Default (Tsundoku)';

	/// Helper text under interface language selector
	///
	/// en: 'Choose the primary language for controls and navigation'
	String get languageDescription => 'Choose the primary language for controls and navigation';

	/// Section title for selecting interface language in Appearance settings
	///
	/// en: 'Interface Language'
	String get languageTitle => 'Interface Language';

	/// en: 'Appearance'
	String get title => 'Appearance';

	/// en: 'Русский'
	String get russianLanguageName => 'Русский';

	/// en: 'English'
	String get englishLanguageName => 'English';
}

// Path: settingsModal.backup
class Translations$settingsModal$backup$en {
	Translations$settingsModal$backup$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cancel'
	String get cancelButton => 'Cancel';

	/// en: 'Yes, restore database'
	String get confirmButton => 'Yes, restore database';

	/// en: 'Confirm Restore'
	String get confirmModalTitle => 'Confirm Restore';

	/// en: 'Are you sure you want to restore data from the selected archive? The current database and all cover files will be overwritten. This action cannot be undone.'
	String get confirmModalWarning => 'Are you sure you want to restore data from the selected archive? The current database and all cover files will be overwritten. This action cannot be undone.';

	/// en: 'DELETE'
	String get confirmationWord => 'DELETE';

	/// en: 'Danger Zone'
	String get dangerZone => 'Danger Zone';

	/// en: 'Download Backup'
	String get exportButton => 'Download Backup';

	/// en: 'Download CSV'
	String get exportCsvButton => 'Download CSV';

	/// en: 'Export titles to JSON or CSV and load them again via Import → Custom. Series progress is a single episode count. Only the current attempt is exported. Use a ZIP backup to preserve repeat history, seasons, covers and attachments.'
	String get exportDataDescription => 'Export titles to JSON or CSV and load them again via Import → Custom. Series progress is a single episode count. Only the current attempt is exported. Use a ZIP backup to preserve repeat history, seasons, covers and attachments.';

	/// en: 'Data Table Export'
	String get exportDataTitle => 'Data Table Export';

	/// en: 'Creates a complete standalone archive of your media library: SQLite database and all downloaded covers in original quality.'
	String get exportDescription => 'Creates a complete standalone archive of your media library: SQLite database and all downloaded covers in original quality.';

	/// en: 'Download JSON'
	String get exportJsonButton => 'Download JSON';

	/// en: 'Export Backup'
	String get exportTitle => 'Export Backup';

	/// en: 'Creating archive...'
	String get exporting => 'Creating archive...';

	/// en: 'Exporting...'
	String get exportingTable => 'Exporting...';

	/// en: 'Keep configured API keys'
	String get keepApiKeys => 'Keep configured API keys';

	/// en: 'Reset data...'
	String get resetButton => 'Reset data...';

	/// en: 'Delete entire library'
	String get resetConfirmButton => 'Delete entire library';

	/// en: 'Permanently delete selected categories or clear the entire library.'
	String get resetDescription => 'Permanently delete selected categories or clear the entire library.';

	/// en: 'Media library reset successfully'
	String get resetSuccess => 'Media library reset successfully';

	/// en: 'Selected categories cleared'
	String get resetCategoriesSuccess => 'Selected categories cleared';

	/// en: 'Update the server to delete several categories at once.'
	String get resetBatchRequiresUpdate => 'Update the server to delete several categories at once.';

	/// en: 'Select all categories'
	String get resetSelectAll => 'Select all categories';

	/// en: 'Delete selected ({count: int})'
	String resetSelectedButton({required int count}) => 'Delete selected (${count})';

	/// en: 'Reset Media Library'
	String get resetTitle => 'Reset Media Library';

	/// en: 'Permanently deletes all titles, lists, activity history, and covers.'
	String get resetWarning => 'Permanently deletes all titles, lists, activity history, and covers.';

	/// en: 'Resetting media library...'
	String get resetting => 'Resetting media library...';

	/// en: 'Restoring will completely replace the current database and saved covers with data from the archive. It is recommended to make a fresh backup first.'
	String get restoreDescription => 'Restoring will completely replace the current database and saved covers with data from the archive. It is recommended to make a fresh backup first.';

	/// en: 'Database restored successfully. The page will reload...'
	String get restoreSuccess => 'Database restored successfully. The page will reload...';

	/// en: 'Backup verified'
	String get restoreQueued => 'Backup verified';

	/// en: 'Restart the Tsundoku server to apply the backup. Your current library stays active until then.'
	String get restoreRestartDescription => 'Restart the Tsundoku server to apply the backup. Your current library stays active until then.';

	/// en: 'Restore from Backup'
	String get restoreTitle => 'Restore from Backup';

	/// en: 'Restoring...'
	String get restoring => 'Restoring...';

	/// en: 'Restore from file...'
	String get selectFileButton => 'Restore from file...';

	/// en: 'Selected file:'
	String get selectedFileLabel => 'Selected file:';

	/// en: 'Backup and Restore'
	String get title => 'Backup and Restore';

	/// en: 'Type the confirmation word: {word: String}'
	String typeToConfirm({required String word}) => 'Type the confirmation word: ${word}';

	/// en: 'Configuration Transfer (settings.jsonc)'
	String get transferTitle => 'Configuration Transfer (settings.jsonc)';

	/// en: 'One file with all app settings: window, appearance, import presets, pace, sources and proxies. Export it to move your setup to another device (including your phone), or import a file you saved earlier.'
	String get transferDescription => 'One file with all app settings: window, appearance, import presets, pace, sources and proxies. Export it to move your setup to another device (including your phone), or import a file you saved earlier.';

	/// en: 'Export settings.jsonc'
	String get transferExportButton => 'Export settings.jsonc';

	/// en: 'Import settings.jsonc'
	String get transferImportButton => 'Import settings.jsonc';

	/// en: 'Exporting…'
	String get transferExporting => 'Exporting…';

	/// en: 'Applying…'
	String get transferImporting => 'Applying…';

	/// en: 'Settings applied'
	String get transferImportSuccess => 'Settings applied';

	/// en: 'settings.jsonc has been applied here and on the server.'
	String get transferImportSuccessDesc => 'settings.jsonc has been applied here and on the server.';

	/// en: 'The file is not valid JSON/JSONC.'
	String get transferImportInvalid => 'The file is not valid JSON/JSONC.';

	/// en: 'The selected archive is empty.'
	String get emptyArchive => 'The selected archive is empty.';

	/// en: 'Export'
	String get transferExport => 'Export';

	/// en: 'Import'
	String get transferImport => 'Import';
}

// Path: settingsModal.closeBehavior
class Translations$settingsModal$closeBehavior$en {
	Translations$settingsModal$closeBehavior$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Radio option title to prompt on window close
	///
	/// en: 'Ask on close (default)'
	String get ask => 'Ask on close (default)';

	/// Description for Ask on close behavior
	///
	/// en: 'Show a prompt when closing the window: minimize to tray or exit.'
	String get askDescription => 'Show a prompt when closing the window: minimize to tray or exit.';

	/// en: 'Choose how Tsundoku behaves when the interface window is closed'
	String get description => 'Choose how Tsundoku behaves when the interface window is closed';

	/// en: 'Full exit'
	String get exit => 'Full exit';

	/// en: 'Closing the window with the X stops the Tsundoku server completely.'
	String get exitDescription => 'Closing the window with the X stops the Tsundoku server completely.';

	/// en: 'Application settings saved'
	String get savedToast => 'Application settings saved';

	/// en: 'Action on Window Close'
	String get title => 'Action on Window Close';

	/// en: 'Minimize to tray'
	String get tray => 'Minimize to tray';

	/// en: 'The server keeps running in the system tray.'
	String get trayDescription => 'The server keeps running in the system tray.';
}

// Path: settingsModal.confirmMemory
class Translations$settingsModal$confirmMemory$en {
	Translations$settingsModal$confirmMemory$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Clear remembered decisions'
	String get clear => 'Clear remembered decisions';

	/// en: 'All remembered decisions were cleared — confirmation dialogs will ask again.'
	String get clearedDesc => 'All remembered decisions were cleared — confirmation dialogs will ask again.';

	/// en: 'Confirmations reset'
	String get clearedTitle => 'Confirmations reset';

	/// Hint explaining how many confirmation choices are remembered ({count})
	///
	/// en: '(one) {{count: num} remembered decision. The button below clears it — confirmation dialogs will ask again.} (other) {{count: num} remembered decisions. The button below clears them — confirmation dialogs will ask again.} (zero) {No remembered decisions yet: every confirmation asks again.}'
	String hint({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} remembered decision. The button below clears it — confirmation dialogs will ask again.',
		other: '${count} remembered decisions. The button below clears them — confirmation dialogs will ask again.',
		zero: 'No remembered decisions yet: every confirmation asks again.',
	);

	/// en: 'Remembered confirmations'
	String get title => 'Remembered confirmations';
}

// Path: settingsModal.exitApp
class Translations$settingsModal$exitApp$en {
	Translations$settingsModal$exitApp$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Stop Tsundoku (Exit)'
	String get button => 'Stop Tsundoku (Exit)';

	/// en: 'Close Tsundoku'
	String get closeClient => 'Close Tsundoku';

	/// en: 'Stops the Tsundoku server, closes the window, and removes the tray icon.'
	String get description => 'Stops the Tsundoku server, closes the window, and removes the tray icon.';

	/// en: 'Shut Down'
	String get title => 'Shut Down';
}

// Path: settingsModal.launchMode
class Translations$settingsModal$launchMode$en {
	Translations$settingsModal$launchMode$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'App window'
	String get appWindow => 'App window';

	/// en: 'Opens the interface in a separate native window without browser chrome (144 FPS).'
	String get appWindowDescription => 'Opens the interface in a separate native window without browser chrome (144 FPS).';

	/// en: 'Browser tab'
	String get browserTab => 'Browser tab';

	/// en: 'Opens the interface as a regular tab in your default browser.'
	String get browserTabDescription => 'Opens the interface as a regular tab in your default browser.';

	/// en: 'How Tsundoku opens its interface on launch and from the tray.'
	String get description => 'How Tsundoku opens its interface on launch and from the tray.';

	/// en: 'Interface Launch Mode'
	String get title => 'Interface Launch Mode';
}

// Path: settingsModal.reading
class Translations$settingsModal$reading$en {
	Translations$settingsModal$reading$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Book reading speed'
	String get bookPageMinutes => 'Book reading speed';

	/// en: 'Book reading speed must be between 0.2 and 10.0 min/page'
	String get bookSpeedValidation => 'Book reading speed must be between 0.2 and 10.0 min/page';

	/// en: 'Personal reading speed settings used for estimated reading times and statistics.'
	String get description => 'Personal reading speed settings used for estimated reading times and statistics.';

	/// en: 'Manga reading speed'
	String get mangaChapterMinutes => 'Manga reading speed';

	/// en: 'Manga reading speed must be between 0.5 and 30.0 min/ch'
	String get mangaSpeedValidation => 'Manga reading speed must be between 0.5 and 30.0 min/ch';

	/// en: 'Save'
	String get saveButton => 'Save';

	/// en: 'Reading speed settings saved successfully'
	String get savedToast => 'Reading speed settings saved successfully';

	/// en: 'Reading Speed'
	String get title => 'Reading Speed';

	/// en: 'Default: 1.5 min/p. · Range: 0.2–10.0'
	String get bookPageMinutesCaption => 'Default: 1.5 min/p. · Range: 0.2–10.0';

	/// en: 'min/p.'
	String get bookPageMinutesUnit => 'min/p.';

	/// en: 'Default: 6.0 min/ch. · Range: 0.5–30.0'
	String get mangaChapterMinutesCaption => 'Default: 6.0 min/ch. · Range: 0.5–30.0';

	/// en: 'min/ch.'
	String get mangaChapterMinutesUnit => 'min/ch.';
}

// Path: settingsModal.search
class Translations$settingsModal$search$en {
	Translations$settingsModal$search$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Drag to reorder'
	String get dragHint => 'Drag to reorder';

	/// Fallback priority badge for source position {order}
	///
	/// en: 'Backup ({order: num})'
	String fallback({required num order}) => 'Backup (${order})';

	/// en: 'Down'
	String get moveDown => 'Down';

	/// en: 'Up'
	String get moveUp => 'Up';

	late final Translations$settingsModal$search$navCategories$en navCategories = Translations$settingsModal$search$navCategories$en.internal(_root);

	/// en: 'Configure the order of media type sections when searching All.'
	String get orderHint => 'Configure the order of media type sections when searching All.';

	/// en: 'Category order in "All" search'
	String get orderTitle => 'Category order in "All" search';

	/// Badge marking the #1 primary search provider for a media type
	///
	/// en: 'Primary'
	String get primary => 'Primary';

	/// en: 'Source priority saved'
	String get prioritySaved => 'Source priority saved';

	/// en: 'Order saved'
	String get saved => 'Order saved';

	/// en: 'The order is saved even for disabled sources. Search skips disabled sources and tries the next one if there are no results.'
	String get sourcePriorityHint => 'The order is saved even for disabled sources. Search skips disabled sources and tries the next one if there are no results.';

	/// en: 'Source priority by media type'
	String get sourcePriorityTitle => 'Source priority by media type';

	/// en: 'Kinopoisk'
	String get kinopoisk => 'Kinopoisk';

	/// en: 'Offline Database'
	String get offlineDatabase => 'Offline Database';
}

// Path: settingsModal.sources
class Translations$settingsModal$sources$en {
	Translations$settingsModal$sources$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	Map<String, String> get providerDescriptions => {
		'anilist': 'Catalog and ratings for anime and manga',
		'imdb': 'Film and television catalog',
		'kinopoisk': 'Russian and international releases and ratings',
		'kitsu': 'Community ratings for anime and manga',
		'livelib': 'Russian book catalog and reader ratings',
		'mangadex': 'Manga and manhwa chapters, volumes and ratings',
		'mangalib': 'Manga catalog and reader',
		'mangaupdates': 'Manga and manhwa catalog and ratings',
		'openlibrary': 'Book catalog and reader ratings',
		'rawg': 'Video game catalog and ratings',
		'shikimori': 'Anime and manga catalog with community ratings',
		'simkl': 'Tracking and ratings for anime, films and TV series',
		'sociallib': 'Combined MangaLib, RanobeLib and AnimeLib catalogs',
		'steam': 'PC games and achievements. A Web API key adds the full achievement catalog and syncs unlocked achievements by SteamID64.',
		'tmdb': 'Film and television catalog and ratings',
	};
	late final Translations$settingsModal$sources$browserSession$en browserSession = Translations$settingsModal$sources$browserSession$en.internal(_root);

	/// en: 'Current key:'
	String get currentKey => 'Current key:';

	/// Prefix label before masked API key
	///
	/// en: 'Current key: '
	String get currentKeyColon => 'Current key: ';

	/// en: 'Metadata and rating providers supported by the application.'
	String get description => 'Metadata and rating providers supported by the application.';

	/// Button to disable an external metadata source
	///
	/// en: 'Disable'
	String get disable => 'Disable';

	/// en: 'Disabled'
	String get disabledBadge => 'Disabled';

	/// Button to enable an external metadata source
	///
	/// en: 'Enable'
	String get enable => 'Enable';

	/// en: 'Enabled'
	String get enabledBadge => 'Enabled';

	/// en: 'All types'
	String get filterAll => 'All types';

	/// en: 'Filter by type'
	String get filterLabel => 'Filter by type';

	/// Label before media type filter chips in Sources tab
	///
	/// en: 'Filter by type:'
	String get filterLabelColon => 'Filter by type:';

	/// en: 'Enter API key...'
	String get inputPlaceholder => 'Enter API key...';

	/// en: 'API key configured (encrypted in SQLite)'
	String get keyConfigured => 'API key configured (encrypted in SQLite)';

	/// en: 'API key missing'
	String get keyMissing => 'API key missing';

	/// en: 'API key required'
	String get keyRequired => 'API key required';

	/// en: 'Official APIs'
	String get kindApi => 'Official APIs';

	/// en: 'Site scrapers'
	String get kindScrapers => 'Site scrapers';

	/// en: 'No API key needed'
	String get noKeyRequired => 'No API key needed';

	late final Translations$settingsModal$sources$offline$en offline = Translations$settingsModal$sources$offline$en.internal(_root);

	/// en: 'API key optional'
	String get optionalKey => 'API key optional';

	/// en: 'API key is optional (search, covers & achievements work without it). Only needed for importing your library by SteamID'
	String get optionalKeyHint => 'API key is optional (search, covers & achievements work without it). Only needed for importing your library by SteamID';

	/// Count of enabled/available providers for a media type ({count})
	///
	/// en: '(one) {{count: num} source} (other) {{count: num} sources} (zero) {0 sources}'
	String providersCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} source',
		other: '${count} sources',
		zero: '0 sources',
	);

	late final Translations$settingsModal$sources$proxy$en proxy = Translations$settingsModal$sources$proxy$en.internal(_root);

	/// en: 'Replace API key...'
	String get replaceKeyPlaceholder => 'Replace API key...';

	/// en: 'Failed to save API key'
	String get saveError => 'Failed to save API key';

	/// en: 'Save key'
	String get saveKey => 'Save key';

	/// en: 'API key saved and encrypted successfully'
	String get saved => 'API key saved and encrypted successfully';

	/// Loading label while saving a source API key
	///
	/// en: 'Saving…'
	String get savingKey => 'Saving…';

	/// en: 'Web scraper (No API)'
	String get scraperBadge => 'Web scraper (No API)';

	/// en: 'Site scrapers let you find and add titles from platforms with no public API (in the Mihon/Tachiyomi extension style). Once such sources ship, they will be listed here — each with its own toggle and a reachability check.'
	String get scraperEmptyText => 'Site scrapers let you find and add titles from platforms with no public API (in the Mihon/Tachiyomi extension style). Once such sources ship, they will be listed here — each with its own toggle and a reachability check.';

	/// en: 'No site scrapers yet'
	String get scraperEmptyTitle => 'No site scrapers yet';

	/// Toast title when {source} is disabled
	///
	/// en: '{source: String}: Disabled'
	String sourceDisabledStatus({required String source}) => '${source}: Disabled';

	/// Toast title when {source} is enabled
	///
	/// en: '{source: String}: Enabled'
	String sourceEnabledStatus({required String source}) => '${source}: Enabled';

	/// en: 'Test connection'
	String get testConnection => 'Test connection';

	/// en: 'Connection failed'
	String get testFailed => 'Connection failed';

	/// Connection test success badge with round-trip latency in ms ({ms})
	///
	/// en: 'Connected ({ms: num} ms)'
	String testSuccess({required num ms}) => 'Connected (${ms} ms)';

	/// en: 'Testing...'
	String get testing => 'Testing...';

	/// en: 'Supported Sources'
	String get title => 'Supported Sources';
}

// Path: settingsModal.storage
class Translations$settingsModal$storage$en {
	Translations$settingsModal$storage$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Covers:'
	String get coversPathLabel => 'Covers:';

	/// en: 'Data path'
	String get customPathLabel => 'Data path';

	/// en: '/path/to/data'
	String get customPathPlaceholder => '/path/to/data';

	/// en: 'Database:'
	String get dbPathLabel => 'Database:';

	/// en: 'Choose where the app stores the database, covers, and logs. Changes take effect after restart.'
	String get description => 'Choose where the app stores the database, covers, and logs. Changes take effect after restart.';

	/// en: 'Library search complete'
	String get franchiseDoneToast => 'Library search complete';

	/// en: 'Quick library search'
	String get franchiseRescanButton => 'Quick library search';

	/// en: 'Finds possible franchises using library data and saved relations.'
	String get franchiseRescanDescription => 'Finds possible franchises using library data and saved relations.';

	/// en: 'Franchise suggestions'
	String get franchiseRescanTitle => 'Franchise suggestions';

	/// en: 'Scanned {scanned: num} titles. New suggestions: {suggestions: num}.'
	String franchiseScanSummary({required num scanned, required num suggestions}) => 'Scanned ${scanned} titles. New suggestions: ${suggestions}.';

	/// en: 'Franchise counting in statistics'
	String get franchiseCountingTitle => 'Franchise counting in statistics';

	/// en: 'Reading and watching totals always include all titles in the franchise.'
	String get franchiseCountingDescription => 'Reading and watching totals always include all titles in the franchise.';

	/// en: 'Count as one'
	String get franchiseCountAsOne => 'Count as one';

	/// en: 'Count each title separately'
	String get franchiseCountMembers => 'Count each title separately';

	/// en: 'Logs:'
	String get logsPathLabel => 'Logs:';

	/// en: 'Migrate existing data to new location'
	String get migrateLabel => 'Migrate existing data to new location';

	/// en: 'Custom path'
	String get modeCustom => 'Custom path';

	/// en: 'Default (system folder)'
	String get modeDefault => 'Default (system folder)';

	/// en: 'Near application (portable)'
	String get modePortable => 'Near application (portable)';

	/// en: 'Save and Restart'
	String get saveButton => 'Save and Restart';

	/// en: 'Settings saved. The app will restart...'
	String get savedToast => 'Settings saved. The app will restart...';

	/// en: 'Saving...'
	String get saving => 'Saving...';

	/// en: 'Clear search cache'
	String get searchCacheClearButton => 'Clear search cache';

	/// en: 'Search query cache cleared'
	String get searchCacheClearedToast => 'Search query cache cleared';

	/// en: 'Clear the search query cache? All stored answers will be removed and the next searches will go back to the external providers.'
	String get searchCacheConfirm => 'Clear the search query cache? All stored answers will be removed and the next searches will go back to the external providers.';

	/// en: 'Successful answers from external search providers and their preview images are stored for 3 days (72 hours) in a separate cache (search_cache.db and search_cache_images/), so repeat queries don't burn API rate limits or hit captchas. The main database and the media library are untouched.'
	String get searchCacheDescription => 'Successful answers from external search providers and their preview images are stored for 3 days (72 hours) in a separate cache (search_cache.db and search_cache_images/), so repeat queries don\'t burn API rate limits or hit captchas. The main database and the media library are untouched.';

	/// Search cache disk usage line showing {entries}, {images}, and {size}
	///
	/// en: 'Entries: {entries: num} · Images: {images: num} · On disk: {size: String}'
	String searchCacheStats({required num entries, required num images, required String size}) => 'Entries: ${entries} · Images: ${images} · On disk: ${size}';

	/// en: 'Search Query Cache'
	String get searchCacheTitle => 'Search Query Cache';

	/// en: 'Data Storage'
	String get title => 'Data Storage';

	/// en: 'Settings file (settings.jsonc)'
	String get settingsFile => 'Settings file (settings.jsonc)';

	/// en: 'Storage config (storage.json)'
	String get storageConfigFile => 'Storage config (storage.json)';

	/// en: 'Client local settings'
	String get clientLocalSettings => 'Client local settings';

	/// en: 'Maintenance'
	String get maintenance => 'Maintenance';

	/// en: 'Path copied'
	String get pathCopied => 'Path copied';

	/// en: 'Click to copy path'
	String get copyPathHint => 'Click to copy path';

	/// en: 'Dev Sandbox is active. Data, database, covers, and logs are stored in the project’s data-dev folder. Writes to the user’s system folder are disabled.'
	String get devSandboxNotice => 'Dev Sandbox is active. Data, database, covers, and logs are stored in the project’s data-dev folder. Writes to the user’s system folder are disabled.';

	/// en: 'Current data location:'
	String get currentDataLocation => 'Current data location:';

	/// en: 'New location (data will move here after saving):'
	String get nextDataLocation => 'New location (data will move here after saving):';

	/// en: '{entries: int} entries, {images: int} images ({size: String})'
	String searchCacheSummary({required int entries, required int images, required String size}) => '${entries} entries, ${images} images (${size})';
}

// Path: settingsModal.tabs
class Translations$settingsModal$tabs$en {
	Translations$settingsModal$tabs$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'API & Access'
	String get apiTokens => 'API & Access';

	/// en: 'Appearance'
	String get appearance => 'Appearance';

	/// en: 'Backup'
	String get backup => 'Backup';

	/// en: 'Application'
	String get desktop => 'Application';

	/// en: 'Import'
	String get import => 'Import';

	/// en: 'Reading Speed'
	String get reading => 'Reading Speed';

	/// en: 'Search'
	String get search => 'Search';

	/// en: 'Sources'
	String get sources => 'Sources';

	/// en: 'Storage'
	String get storage => 'Storage';

	/// en: 'Updates'
	String get update => 'Updates';
}

// Path: settingsModal.update
class Translations$settingsModal$update$en {
	Translations$settingsModal$update$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Update applied, restarting server...'
	String get appliedToast => 'Update applied, restarting server...';

	/// en: 'Package size: {size: String}'
	String assetSize({required String size}) => 'Package size: ${size}';

	/// en: 'Compare commits on GitHub'
	String get changelogCompareCommits => 'Compare commits on GitHub';

	/// en: 'What's new in current version (v{version: String})'
	String changelogCurrentVersionTitle({required String version}) => 'What\'s new in current version (v${version})';

	/// en: 'GitHub release notes are empty — showing key highlights for the current version.'
	String get changelogFallbackHint => 'GitHub release notes are empty — showing key highlights for the current version.';

	/// en: 'Release history'
	String get changelogHistoryTitle => 'Release history';

	/// en: 'What's new in {version: String}'
	String changelogNewVersionTitle({required String version}) => 'What\'s new in ${version}';

	/// en: 'Published: {date: String}'
	String changelogPublishedAt({required String date}) => 'Published: ${date}';

	/// en: 'Changelog'
	String get changelogTitle => 'Changelog';

	/// en: 'Check for updates'
	String get checkButton => 'Check for updates';

	/// en: 'Checking for updates...'
	String get checking => 'Checking for updates...';

	/// en: 'Version: {version: String}'
	String currentVersion({required String version}) => 'Version: ${version}';

	/// en: 'Download and install update'
	String get installButton => 'Download and install update';

	/// en: 'Downloading and installing update... The app will restart automatically'
	String get installingStatus => 'Downloading and installing update... The app will restart automatically';

	/// en: 'Failed to retrieve version information.'
	String get loadFailed => 'Failed to retrieve version information.';

	/// en: 'Open on GitHub'
	String get openOnGithub => 'Open on GitHub';

	/// en: 'Release notes'
	String get releaseNotesTitle => 'Release notes';

	/// en: 'Server restarted successfully'
	String get restartedToast => 'Server restarted successfully';

	/// en: 'Retry'
	String get retryButton => 'Retry';

	/// en: 'Downloading update...'
	String get stageDownloading => 'Downloading update...';

	/// en: 'Extracting files...'
	String get stageExtracting => 'Extracting files...';

	/// en: 'Applying and restarting...'
	String get stageRestarting => 'Applying and restarting...';

	late final Translations$settingsModal$update$unavailableReasons$en unavailableReasons = Translations$settingsModal$update$unavailableReasons$en.internal(_root);

	/// en: 'You are running the latest version.'
	String get upToDate => 'You are running the latest version.';

	/// en: 'Update available: {current: String} → {latest: String}'
	String updateAvailable({required String current, required String latest}) => 'Update available: ${current} → ${latest}';

	/// en: 'The running version did not change.'
	String get runningVersionDidNotChange => 'The running version did not change.';

	/// en: 'No release notes are available.'
	String get noReleaseNotes => 'No release notes are available.';

	/// en: 'Preparing update…'
	String get preparingUpdate => 'Preparing update…';
}

// Path: settingsModal.sections
class Translations$settingsModal$sections$en {
	Translations$settingsModal$sections$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$settingsModal$sections$general$en general = Translations$settingsModal$sections$general$en.internal(_root);
	late final Translations$settingsModal$sections$sources$en sources = Translations$settingsModal$sections$sources$en.internal(_root);
	late final Translations$settingsModal$sections$data$en data = Translations$settingsModal$sections$data$en.internal(_root);
	late final Translations$settingsModal$sections$access$en access = Translations$settingsModal$sections$access$en.internal(_root);
	late final Translations$settingsModal$sections$app$en app = Translations$settingsModal$sections$app$en.internal(_root);

	/// en: 'Providers'
	String get providers => 'Providers';

	/// en: 'Priority and order'
	String get priorityAndOrder => 'Priority and order';

	/// en: 'Network and offline databases'
	String get networkAndOfflineDatabases => 'Network and offline databases';

	/// en: 'Backups and export'
	String get backupsAndExport => 'Backups and export';

	/// en: 'Search settings'
	String get searchHint => 'Search settings';

	/// en: 'No settings found'
	String get noSettingsFound => 'No settings found';

	/// en: 'Clear search'
	String get clearSearch => 'Clear search';

	/// en: 'Application'
	String get applicationGroup => 'Application';

	/// en: 'Content'
	String get contentGroup => 'Content';

	/// en: 'System'
	String get systemGroup => 'System';

	/// en: 'brightness theme palette accent contrast surfaces colors density motion artwork dark light graphite custom hex deep black catppuccin raspberry fjord sand evergreen monochrome language icon sidebar subcategories blur blurred blurring hide covers'
	String get appearanceSearchTerms => 'brightness theme palette accent contrast surfaces colors density motion artwork dark light graphite custom hex deep black catppuccin raspberry fjord sand evergreen monochrome language icon sidebar subcategories blur blurred blurring hide covers';

	/// en: 'sources API keys web scrapers'
	String get sourcesSearchTerms => 'sources API keys web scrapers';

	/// en: 'categories search order sources aliases commands'
	String get searchSearchTerms => 'categories search order sources aliases commands';

	/// en: 'proxy offline mode databases'
	String get networkSearchTerms => 'proxy offline mode databases';

	/// en: 'storage location folder cache franchises maintenance statistics counting count as one count each title separately quick library search'
	String get storageSearchTerms => 'storage location folder cache franchises maintenance statistics counting count as one count each title separately quick library search';

	/// en: 'backup restore reset library settings JSON CSV'
	String get backupSearchTerms => 'backup restore reset library settings JSON CSV';

	/// en: 'servers connections token authorization'
	String get apiTokensSearchTerms => 'servers connections token authorization';

	/// en: 'window tray quit confirmations'
	String get desktopSearchTerms => 'window tray quit confirmations';

	/// en: 'version install updates'
	String get updateSearchTerms => 'version install updates';

	/// en: 'speed books manga reading'
	String get readingSearchTerms => 'speed books manga reading';
}

// Path: sort.criteria
class Translations$sort$criteria$en {
	Translations$sort$criteria$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Completion date'
	String get completedAt => 'Completion date';

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'My rating'
	String get userRating => 'My rating';

	/// en: 'Release year'
	String get releaseYear => 'Release year';

	/// en: 'Date added'
	String get createdAt => 'Date added';

	/// en: 'Progress'
	String get progress => 'Progress';
}

// Path: sort.shortCriteria
class Translations$sort$shortCriteria$en {
	Translations$sort$shortCriteria$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Completion date'
	String get completedAt => 'Completion date';

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'Rating'
	String get userRating => 'Rating';

	/// en: 'Year'
	String get releaseYear => 'Year';

	/// en: 'Added'
	String get createdAt => 'Added';

	/// en: 'Progress'
	String get progress => 'Progress';
}

// Path: stats.badges
class Translations$stats$badges$en {
	Translations$stats$badges$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$stats$badges$bibliophile$en bibliophile = Translations$stats$badges$bibliophile$en.internal(_root);
	late final Translations$stats$badges$hundredClub$en hundredClub = Translations$stats$badges$hundredClub$en.internal(_root);
	late final Translations$stats$badges$omnivore$en omnivore = Translations$stats$badges$omnivore$en.internal(_root);
	late final Translations$stats$badges$perfectionist$en perfectionist = Translations$stats$badges$perfectionist$en.internal(_root);
	late final Translations$stats$badges$streakMaster$en streakMaster = Translations$stats$badges$streakMaster$en.internal(_root);
	late final Translations$stats$badges$timeKeeper$en timeKeeper = Translations$stats$badges$timeKeeper$en.internal(_root);
}

// Path: stats.genreCategories
class Translations$stats$genreCategories$en {
	Translations$stats$genreCategories$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'All'
	String get all => 'All';

	/// en: 'Anime'
	String get anime => 'Anime';

	/// en: 'Books'
	String get book => 'Books';

	/// en: 'Games'
	String get game => 'Games';

	/// en: 'Manga'
	String get manga => 'Manga';

	/// en: 'Movies'
	String get movie => 'Movies';

	/// en: 'TV shows'
	String get series => 'TV shows';
}

// Path: stats.months
class Translations$stats$months$en {
	Translations$stats$months$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Apr'
	String get apr => 'Apr';

	/// en: 'Aug'
	String get aug => 'Aug';

	/// en: 'Dec'
	String get dec => 'Dec';

	/// en: 'Feb'
	String get feb => 'Feb';

	/// en: 'Jan'
	String get jan => 'Jan';

	/// en: 'Jul'
	String get jul => 'Jul';

	/// en: 'Jun'
	String get jun => 'Jun';

	/// en: 'Mar'
	String get mar => 'Mar';

	/// en: 'May'
	String get may => 'May';

	/// en: 'Nov'
	String get nov => 'Nov';

	/// en: 'Oct'
	String get oct => 'Oct';

	/// en: 'Sep'
	String get sep => 'Sep';
}

// Path: stats.taste
class Translations$stats$taste$en {
	Translations$stats$taste$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'vs'
	String get comparisonDivider => 'vs';

	/// en: 'The big letdown'
	String get disappointment => 'The big letdown';

	/// en: 'The world loved it, you didn't'
	String get disappointmentHint => 'The world loved it, you didn\'t';

	/// en: 'Gap'
	String get divergenceBadge => 'Gap';

	/// en: 'No titles with both your score and a world rating yet.'
	String get divergenceEmpty => 'No titles with both your score and a world rating yet.';

	/// en: 'Me against the world'
	String get divergenceTitle => 'Me against the world';

	late final Translations$stats$taste$dropAnalytics$en dropAnalytics = Translations$stats$taste$dropAnalytics$en.internal(_root);

	/// en: 'Not enough data yet — add and rate titles to reveal your taste profile.'
	String get emptyData => 'Not enough data yet — add and rate titles to reveal your taste profile.';

	/// en: 'Decades of your favorite titles (rated 8+ or completed)'
	String get eraHint => 'Decades of your favorite titles (rated 8+ or completed)';

	/// en: 'Golden era'
	String get eraTitle => 'Golden era';

	Map<String, String> get eras => {
		'1980s': '1980s',
		'1990s': '1990s',
		'2000s': '2000s',
		'2010s': '2010s',
		'2020s': '2020s',
		'pre-1980': 'Before 1980',
	};

	/// en: 'My hidden gem'
	String get hiddenGem => 'My hidden gem';

	/// en: 'Your score towers over the world's'
	String get hiddenGemHint => 'Your score towers over the world\'s';

	/// en: 'Completion'
	String get paradoxCompletion => 'Completion';

	/// en: 'Dropped'
	String get paradoxDrop => 'Dropped';

	/// en: 'Genre paradox'
	String get paradoxTitle => 'Genre paradox';

	/// en: 'Taste archetype'
	String get personaBadge => 'Taste archetype';

	late final Translations$stats$taste$personas$en personas = Translations$stats$taste$personas$en.internal(_root);

	/// en: 'Area — the genre's share of your library, ★ — your average score'
	String get radarHint => 'Area — the genre\'s share of your library, ★ — your average score';

	/// en: 'Taste radar'
	String get radarTitle => 'Taste radar';

	/// Column header in Critical Divergence table
	///
	/// en: 'Your score · World rating'
	String get scoreComparisonHeader => 'Your score · World rating';

	/// en: 'Includes dropped titles and scores of 5 or lower.'
	String get sunkCostAdvice => 'Includes dropped titles and scores of 5 or lower.';

	/// Sunk cost legend row showing {category} and {hours}
	///
	/// en: '{category: String}: {hours: num} h'
	String sunkCostCategoryHours({required String category, required num hours}) => '${category}: ${hours} h';

	/// Summary showing {hours} and {percent}% of time spent on low-rated/dropped titles
	///
	/// en: '{hours: String} h ({percent: String}% of your total time) went to titles you didn't enjoy or dropped'
	String sunkCostMessage({required String hours, required String percent}) => '${hours} h (${percent}% of your total time) went to titles you didn\'t enjoy or dropped';

	/// en: 'Other'
	String get sunkCostOther => 'Other';

	/// en: 'Lost time syndrome'
	String get sunkCostTitle => 'Lost time syndrome';

	/// Count of titles in the low-score/dropped red zone ({count})
	///
	/// en: 'titles in the red zone: {count: num}'
	String sunkCostTitlesCount({required num count}) => 'titles in the red zone: ${count}';

	late final Translations$stats$taste$traits$en traits = Translations$stats$taste$traits$en.internal(_root);

	/// en: 'World rating'
	String get worldScore => 'World rating';

	/// en: 'Your score'
	String get yourScore => 'Your score';
}

// Path: timeBudget.options
class Translations$timeBudget$options$en {
	Translations$timeBudget$options$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'All'
	String get all => 'All';

	/// en: '1 h'
	String get h1 => '1 h';

	/// en: '1.5 h'
	String get h1_5 => '1.5 h';

	/// en: '2 h+'
	String get h2_plus => '2 h+';

	/// en: '15 m'
	String get m15 => '15 m';

	/// en: '30 m'
	String get m30 => '30 m';

	/// en: '45 m'
	String get m45 => '45 m';
}

// Path: views.listModal
class Translations$views$listModal$en {
	Translations$views$listModal$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// Cancel button on the create/edit list modal
	///
	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// Save button on the create/edit list modal
	///
	/// en: 'Save'
	String get save => 'Save';

	/// Saving indicator on the create/edit list modal
	///
	/// en: 'Saving…'
	String get saving => 'Saving…';
}

// Path: createModal.fields.bookFormats
class Translations$createModal$fields$bookFormats$en {
	Translations$createModal$fields$bookFormats$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Audiobook'
	String get audiobook => 'Audiobook';

	/// en: 'Standard Book'
	String get book => 'Standard Book';

	/// en: 'Comics'
	String get comics => 'Comics';

	/// en: 'E-book'
	String get ebook => 'E-book';

	/// en: 'Light Novel'
	String get light_novel => 'Light Novel';

	/// en: 'Web Novel'
	String get web_novel => 'Web Novel';
}

// Path: importModal.preview.statuses
class Translations$importModal$preview$statuses$en {
	Translations$importModal$preview$statuses$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$importModal$preview$statuses$game$en game = Translations$importModal$preview$statuses$game$en.internal(_root);
	late final Translations$importModal$preview$statuses$video$en video = Translations$importModal$preview$statuses$video$en.internal(_root);
	late final Translations$importModal$preview$statuses$reading$en reading = Translations$importModal$preview$statuses$reading$en.internal(_root);
	late final Translations$importModal$preview$statuses$mixed$en mixed = Translations$importModal$preview$statuses$mixed$en.internal(_root);
}

// Path: settingsModal.apiTokens.policyModes
class Translations$settingsModal$apiTokens$policyModes$en {
	Translations$settingsModal$apiTokens$policyModes$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Maximum protection: a token is required for every request, including this PC.'
	String get alwaysDesc => 'Maximum protection: a token is required for every request, including this PC.';

	/// en: 'Always (including this PC)'
	String get alwaysTitle => 'Always (including this PC)';

	/// en: 'Access is open without a token. If a token is provided, its permissions are still checked.'
	String get disabledDesc => 'Access is open without a token. If a token is provided, its permissions are still checked.';

	/// en: 'Do not require (Disabled)'
	String get disabledTitle => 'Do not require (Disabled)';

	/// en: 'This PC (localhost) works without a token; all other devices require a token.'
	String get externalOnlyDesc => 'This PC (localhost) works without a token; all other devices require a token.';

	/// en: 'All external connections (LAN & Internet)'
	String get externalOnlyTitle => 'All external connections (LAN & Internet)';

	/// en: 'Local PC and home Wi-Fi (LAN) work without a token; internet connections require a token.'
	String get publicIpOnlyDesc => 'Local PC and home Wi-Fi (LAN) work without a token; internet connections require a token.';

	/// en: 'Public IPs only (Internet)'
	String get publicIpOnlyTitle => 'Public IPs only (Internet)';
}

// Path: settingsModal.apiTokens.scopes
class Translations$settingsModal$apiTokens$scopes$en {
	Translations$settingsModal$apiTokens$scopes$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Calendar'
	String get calendar => 'Calendar';

	/// en: 'External search'
	String get external => 'External search';

	/// en: 'Goals'
	String get goals => 'Goals';

	/// en: 'History'
	String get history => 'History';

	/// en: 'Background jobs'
	String get jobs => 'Background jobs';

	/// en: 'Lists'
	String get lists => 'Lists';

	/// en: 'Library'
	String get media => 'Library';

	/// en: 'Seasons & episodes'
	String get seasons => 'Seasons & episodes';

	/// en: 'Settings'
	String get settings => 'Settings';

	/// en: 'System & logs'
	String get system => 'System & logs';
}

// Path: settingsModal.appearance.coverBlurPicker
class Translations$settingsModal$appearance$coverBlurPicker$en {
	Translations$settingsModal$appearance$coverBlurPicker$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Select 18+ (HentaiLib, SlashLib)'
	String get selectAdult => 'Select 18+ (HentaiLib, SlashLib)';

	/// en: 'Clear all'
	String get clearAll => 'Clear all';

	/// en: 'Selected: {count: int}'
	String selectedCount({required int count}) => 'Selected: ${count}';

	/// en: 'Lib platforms'
	String get libPlatforms => 'Lib platforms';

	/// en: 'Anime and manga'
	String get animeManga => 'Anime and manga';

	/// en: 'Movies, games, and books'
	String get otherMedia => 'Movies, games, and books';
}

// Path: settingsModal.search.navCategories
class Translations$settingsModal$search$navCategories$en {
	Translations$settingsModal$search$navCategories$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add to navigation'
	String get addBtn => 'Add to navigation';

	/// Cancel creating a promoted sidebar category
	///
	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Custom category'
	String get customOpen => 'Custom category';

	/// en: 'No promoted categories yet — add a preset or create your own.'
	String get emptyText => 'No promoted categories yet — add a preset or create your own.';

	/// en: 'Subcategories like \"Comics\" or \"Light Novels\" get their own navigation section and disappear from the parent category while active. Remove one — items return to the parent.'
	String get hint => 'Subcategories like \"Comics\" or \"Light Novels\" get their own navigation section and disappear from the parent category while active. Remove one — items return to the parent.';

	/// en: 'Icon'
	String get iconLabel => 'Icon';

	/// en: 'Edition format'
	String get kindFormat => 'Edition format';

	/// en: 'Genre'
	String get kindGenre => 'Genre';

	/// en: 'Match by'
	String get kindLabel => 'Match by';

	/// en: 'Tag'
	String get kindTag => 'Tag';

	/// en: 'Parent category'
	String get parentLabel => 'Parent category';

	/// en: 'Remove from sidebar'
	String get removeBtn => 'Remove from sidebar';

	/// en: 'Navigation categories updated'
	String get savedToast => 'Navigation categories updated';

	/// en: 'Promoted sidebar categories'
	String get title => 'Promoted sidebar categories';

	/// en: 'Title'
	String get titleLabel => 'Title';

	/// en: 'e.g. Superheroes'
	String get titleLabelPlaceholder => 'e.g. Superheroes';

	/// en: 'For format — the exact value from the book card (comics, light_novel...); for genre/tag — the genre or tag name.'
	String get valueHint => 'For format — the exact value from the book card (comics, light_novel...); for genre/tag — the genre or tag name.';

	/// en: 'Value'
	String get valueLabel => 'Value';

	/// en: 'comics, light_novel, Comics...'
	String get valuePlaceholder => 'comics, light_novel, Comics...';
}

// Path: settingsModal.sources.browserSession
class Translations$settingsModal$sources$browserSession$en {
	Translations$settingsModal$sources$browserSession$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Session active'
	String get active => 'Session active';

	/// en: '{source: String} session active:'
	String activeFor({required String source}) => '${source} session active:';

	/// en: 'Picked up {source: String} authorization from the browser'
	String detected({required String source}) => 'Picked up ${source} authorization from the browser';

	/// en: 'Pick up the browser session'
	String get detect => 'Pick up the browser session';

	/// en: 'Sign in to {site: String} in your browser and try again'
	String fallbackHint({required String site}) => 'Sign in to ${site} in your browser and try again';

	/// en: 'Enter the token manually'
	String get manualInput => 'Enter the token manually';

	/// en: 'No {source: String} session found in browsers'
	String notFound({required String source}) => 'No ${source} session found in browsers';

	/// en: 'Refresh the browser session'
	String get refresh => 'Refresh the browser session';

	/// en: 'simkl.com client ID'
	String get simklClientId => 'simkl.com client ID';

	/// en: 'Sign in to simkl.com in your browser to pick up the session token automatically.'
	String get simklHint => 'Sign in to simkl.com in your browser to pick up the session token automatically.';

	/// en: 'Search does not require a key. Sign in to access the 18+ catalog and your bookmarks.'
	String get socialLibHint => 'Search does not require a key. Sign in to access the 18+ catalog and your bookmarks.';

	/// en: 'Bearer token (accessToken from lib.social)'
	String get socialLibToken => 'Bearer token (accessToken from lib.social)';

	/// en: 'Optional token (18+ / bookmarks)'
	String get socialLibTokenBadge => 'Optional token (18+ / bookmarks)';
}

// Path: settingsModal.sources.offline
class Translations$settingsModal$sources$offline$en {
	Translations$settingsModal$sources$offline$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: '✓ Active (0.3 ms)'
	String get activeBadge => '✓ Active (0.3 ms)';

	/// Confirm button when deleting a raw offline dump
	///
	/// en: 'Delete'
	String get confirmDeleteBtn => 'Delete';

	/// en: 'Disable this database in search'
	String get dbDisableTitle => 'Disable this database in search';

	/// en: 'Enable this database in search'
	String get dbEnableTitle => 'Enable this database in search';

	/// en: 'Delete source dump'
	String get deleteDumpBtn => 'Delete source dump';

	/// Confirmation prompt before deleting raw offline dump file {file}
	///
	/// en: 'Delete the raw dump "{file: String}"? The .db database stays usable, but reindexing will require downloading the dump again.'
	String deleteDumpConfirm({required String file}) => 'Delete the raw dump "${file}"? The .db database stays usable, but reindexing will require downloading the dump again.';

	/// en: 'Source dump deleted'
	String get deleteDumpDone => 'Source dump deleted';

	/// en: 'Delete the raw source file (free up space) — the indexed database stays'
	String get deleteDumpTooltip => 'Delete the raw source file (free up space) — the indexed database stays';

	/// en: 'To connect your own databases or update data, place files into: data/offline/'
	String get hint => 'To connect your own databases or update data, place files into: data/offline/';

	/// en: 'Inactive'
	String get inactiveBadge => 'Inactive';

	/// en: 'Active'
	String get offlineModeActive => 'Active';

	/// en: 'Disables any external network requests. Search and metadata operate exclusively from local SQLite databases'
	String get offlineModeDesc => 'Disables any external network requests. Search and metadata operate exclusively from local SQLite databases';

	/// en: 'Full Offline Autonomy Mode (Local Databases Only)'
	String get offlineModeTitle => 'Full Offline Autonomy Mode (Local Databases Only)';

	/// Warning banner listing unindexed raw dump files ({files})
	///
	/// en: 'Found raw dump files: {files: String}. Click "Rescan" to build them into fast databases.'
	String pendingDumpsWarning({required String files}) => 'Found raw dump files: ${files}. Click "Rescan" to build them into fast databases.';

	/// en: 'Rescan dumps'
	String get reindexBtn => 'Rescan dumps';

	/// en: 'Background offline dump reindexing started'
	String get reindexToast => 'Background offline dump reindexing started';

	/// en: 'Instant offline search without internet or API rate limits'
	String get subtitle => 'Instant offline search without internet or API rate limits';

	/// Short button label to run a test search against a local offline database
	///
	/// en: 'Test'
	String get testSearchBtn => 'Test';

	/// en: 'Test database search'
	String get testSearchTooltip => 'Test database search';

	/// en: 'Local Offline Databases (Layer 0)'
	String get title => 'Local Offline Databases (Layer 0)';

	/// en: '(one) {{count: num} title} (other) {{count: num} titles}'
	String titleCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${count} title',
		other: '${count} titles',
	);
}

// Path: settingsModal.sources.proxy
class Translations$settingsModal$sources$proxy$en {
	Translations$settingsModal$sources$proxy$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Selective proxying of external sources: HTTP/HTTPS/SOCKS5. Local addresses are never proxied.'
	String get description => 'Selective proxying of external sources: HTTP/HTTPS/SOCKS5. Local addresses are never proxied.';

	/// en: 'Proxy enabled'
	String get enabledLabel => 'Proxy enabled';

	/// en: '{value: num} ms'
	String latency({required num value}) => '${value} ms';

	/// en: 'Set and save the proxy URL first'
	String get needsUrlFirst => 'Set and save the proxy URL first';

	/// en: 'Password (optional)'
	String get passwordLabel => 'Password (optional)';

	/// en: 'Enter proxy password...'
	String get passwordPlaceholder => 'Enter proxy password...';

	/// en: 'Password is stored (encrypted in SQLite). Type a new one to replace it.'
	String get passwordStoredHint => 'Password is stored (encrypted in SQLite). Type a new one to replace it.';

	/// en: 'This source's requests (API and covers) will go through the configured proxy'
	String get perSourceHint => 'This source\'s requests (API and covers) will go through the configured proxy';

	/// en: 'Via proxy'
	String get perSourceToggle => 'Via proxy';

	/// Toast title when proxy toggle changes for {source} ({status})
	///
	/// en: '{source: String}: Via proxy {status: String}'
	String perSourceToggleStatus({required String source, required String status}) => '${source}: Via proxy ${status}';

	/// en: 'Save'
	String get saveButton => 'Save';

	/// en: 'Proxy settings saved — applied immediately, no restart'
	String get savedToast => 'Proxy settings saved — applied immediately, no restart';

	/// en: 'Saving...'
	String get saving => 'Saving...';

	/// en: 'Test proxy'
	String get testButton => 'Test proxy';

	/// en: 'Proxy failed'
	String get testFailed => 'Proxy failed';

	/// en: 'Proxy works'
	String get testOk => 'Proxy works';

	/// en: 'Testing...'
	String get testing => 'Testing...';

	/// en: 'Network & Proxy'
	String get title => 'Network & Proxy';

	/// en: 'Proxy URL'
	String get urlLabel => 'Proxy URL';

	/// en: 'http://127.0.0.1:2080 or socks5://127.0.0.1:1080'
	String get urlPlaceholder => 'http://127.0.0.1:2080 or socks5://127.0.0.1:1080';

	/// en: 'Username (optional)'
	String get usernameLabel => 'Username (optional)';
}

// Path: settingsModal.update.unavailableReasons
class Translations$settingsModal$update$unavailableReasons$en {
	Translations$settingsModal$update$unavailableReasons$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Auto-update is disabled inside a container — update the image manually'
	String get container => 'Auto-update is disabled inside a container — update the image manually';

	/// en: 'No compatible release archive found on GitHub for this OS — download manually'
	String get fallback => 'No compatible release archive found on GitHub for this OS — download manually';

	/// en: 'No Linux archive found in the GitHub release — download manually'
	String get noAssetLinux => 'No Linux archive found in the GitHub release — download manually';

	/// en: 'No Linux AppImage found in the GitHub release — download manually'
	String get noAssetLinuxAppImage => 'No Linux AppImage found in the GitHub release — download manually';

	/// en: 'No Windows archive found in the GitHub release — download manually'
	String get noAssetWindows => 'No Windows archive found in the GitHub release — download manually';

	/// en: 'Application directory is not writable — download the update manually'
	String get readOnly => 'Application directory is not writable — download the update manually';

	/// en: 'Automatic installation requires a trusted release key and a signed archive'
	String get signatureUnavailable => 'Automatic installation requires a trusted release key and a signed archive';

	/// en: 'Auto-update is not supported on this OS — download manually'
	String get unsupportedOs => 'Auto-update is not supported on this OS — download manually';
}

// Path: settingsModal.sections.general
class Translations$settingsModal$sections$general$en {
	Translations$settingsModal$sections$general$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'General'
	String get title => 'General';

	/// en: 'Language, appearance, sidebar, and reading pace.'
	String get description => 'Language, appearance, sidebar, and reading pace.';
}

// Path: settingsModal.sections.sources
class Translations$settingsModal$sections$sources$en {
	Translations$settingsModal$sections$sources$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sources and search'
	String get title => 'Sources and search';

	/// en: 'Where the app gets its data and the order it searches in.'
	String get description => 'Where the app gets its data and the order it searches in.';
}

// Path: settingsModal.sections.data
class Translations$settingsModal$sections$data$en {
	Translations$settingsModal$sections$data$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Library and data'
	String get title => 'Library and data';

	/// en: 'Where your library lives and how to move, back up, or clear it.'
	String get description => 'Where your library lives and how to move, back up, or clear it.';
}

// Path: settingsModal.sections.access
class Translations$settingsModal$sections$access$en {
	Translations$settingsModal$sections$access$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Servers and access'
	String get title => 'Servers and access';

	/// en: 'Which server the app connects to and who can access it remotely.'
	String get description => 'Which server the app connects to and who can access it remotely.';
}

// Path: settingsModal.sections.app
class Translations$settingsModal$sections$app$en {
	Translations$settingsModal$sections$app$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Application'
	String get title => 'Application';

	/// en: 'Window behavior, confirmations, and updates.'
	String get description => 'Window behavior, confirmations, and updates.';
}

// Path: stats.badges.bibliophile
class Translations$stats$badges$bibliophile$en {
	Translations$stats$badges$bibliophile$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Read 1,000+ pages or chapters'
	String get description => 'Read 1,000+ pages or chapters';

	/// en: 'Bibliophile'
	String get title => 'Bibliophile';
}

// Path: stats.badges.hundredClub
class Translations$stats$badges$hundredClub$en {
	Translations$stats$badges$hundredClub$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Complete 100 titles'
	String get description => 'Complete 100 titles';

	/// en: 'Century Club'
	String get title => 'Century Club';
}

// Path: stats.badges.omnivore
class Translations$stats$badges$omnivore$en {
	Translations$stats$badges$omnivore$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Be active in at least 4 media formats'
	String get description => 'Be active in at least 4 media formats';

	/// en: 'Cultural Omnivore'
	String get title => 'Cultural Omnivore';
}

// Path: stats.badges.perfectionist
class Translations$stats$badges$perfectionist$en {
	Translations$stats$badges$perfectionist$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Give a 10-star rating to at least 3 titles'
	String get description => 'Give a 10-star rating to at least 3 titles';

	/// en: 'Perfectionist'
	String get title => 'Perfectionist';
}

// Path: stats.badges.streakMaster
class Translations$stats$badges$streakMaster$en {
	Translations$stats$badges$streakMaster$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Maintain an activity streak of 7 days'
	String get description => 'Maintain an activity streak of 7 days';

	/// en: 'Streak Master'
	String get title => 'Streak Master';
}

// Path: stats.badges.timeKeeper
class Translations$stats$badges$timeKeeper$en {
	Translations$stats$badges$timeKeeper$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Spend 100+ hours with media'
	String get description => 'Spend 100+ hours with media';

	/// en: 'Time Keeper'
	String get title => 'Time Keeper';
}

// Path: stats.taste.dropAnalytics
class Translations$stats$taste$dropAnalytics$en {
	Translations$stats$taste$dropAnalytics$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'avg {value: String}%'
	String averageProgress({required String value}) => 'avg ${value}%';

	/// Insight text showing average progress percentage at drop ({avg}%)
	///
	/// en: 'On average, you drop titles at {avg: num}% of progress'
	String avgDropText({required num avg}) => 'On average, you drop titles at ${avg}% of progress';

	/// en: 'Early drop (<20%)'
	String get earlyDrop => 'Early drop (<20%)';

	/// Early drop legend entry with {count} and {percent}%
	///
	/// en: 'Early drop (<20%): {count: int} ({percent: int}%)'
	String earlyDropStat({required int count, required int percent}) => 'Early drop (<20%): ${count} (${percent}%)';

	/// en: 'No dropped titles yet — everything started is finished or on hold.'
	String get empty => 'No dropped titles yet — everything started is finished or on hold.';

	/// en: 'Most drops happen early, before 20% progress.'
	String get insight => 'Most drops happen early, before 20% progress.';

	/// en: 'Near the end (>70%)'
	String get lateDrop => 'Near the end (>70%)';

	/// Late drop legend entry with {count} and {percent}%
	///
	/// en: 'Near the end (>70%): {count: int} ({percent: int}%)'
	String lateDropStat({required int count, required int percent}) => 'Near the end (>70%): ${count} (${percent}%)';

	/// en: 'Midway (20–70%)'
	String get midDrop => 'Midway (20–70%)';

	/// Midway drop legend entry with {count} and {percent}%
	///
	/// en: 'Midway (20–70%): {count: int} ({percent: int}%)'
	String midDropStat({required int count, required int percent}) => 'Midway (20–70%): ${count} (${percent}%)';

	/// en: 'Point of No Return'
	String get noReturnTitle => 'Point of No Return';

	/// en: 'Drop Analysis'
	String get title => 'Drop Analysis';

	/// en: 'Top drop reasons'
	String get topReasonsTitle => 'Top drop reasons';

	/// Badge showing total dropped titles ({count})
	///
	/// en: 'Total dropped: {count: num}'
	String totalDropped({required num count}) => 'Total dropped: ${count}';
}

// Path: stats.taste.personas
class Translations$stats$taste$personas$en {
	Translations$stats$taste$personas$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$stats$taste$personas$action_junkie$en action_junkie = Translations$stats$taste$personas$action_junkie$en.internal(_root);
	late final Translations$stats$taste$personas$archivist$en archivist = Translations$stats$taste$personas$archivist$en.internal(_root);
	late final Translations$stats$taste$personas$bookworm$en bookworm = Translations$stats$taste$personas$bookworm$en.internal(_root);
	late final Translations$stats$taste$personas$cinephile$en cinephile = Translations$stats$taste$personas$cinephile$en.internal(_root);
	late final Translations$stats$taste$personas$cozy_hedonist$en cozy_hedonist = Translations$stats$taste$personas$cozy_hedonist$en.internal(_root);
	late final Translations$stats$taste$personas$critic$en critic = Translations$stats$taste$personas$critic$en.internal(_root);
	late final Translations$stats$taste$personas$dark_philosopher$en dark_philosopher = Translations$stats$taste$personas$dark_philosopher$en.internal(_root);
	late final Translations$stats$taste$personas$enthusiast$en enthusiast = Translations$stats$taste$personas$enthusiast$en.internal(_root);
	late final Translations$stats$taste$personas$gamer$en gamer = Translations$stats$taste$personas$gamer$en.internal(_root);
	late final Translations$stats$taste$personas$manga_reader$en manga_reader = Translations$stats$taste$personas$manga_reader$en.internal(_root);
	late final Translations$stats$taste$personas$omnivore$en omnivore = Translations$stats$taste$personas$omnivore$en.internal(_root);
	late final Translations$stats$taste$personas$otaku$en otaku = Translations$stats$taste$personas$otaku$en.internal(_root);
	late final Translations$stats$taste$personas$perfectionist$en perfectionist = Translations$stats$taste$personas$perfectionist$en.internal(_root);
	late final Translations$stats$taste$personas$serial_binger$en serial_binger = Translations$stats$taste$personas$serial_binger$en.internal(_root);
	late final Translations$stats$taste$personas$tsundoku_master$en tsundoku_master = Translations$stats$taste$personas$tsundoku_master$en.internal(_root);
	late final Translations$stats$taste$personas$visionary$en visionary = Translations$stats$taste$personas$visionary$en.internal(_root);
}

// Path: stats.taste.traits
class Translations$stats$taste$traits$en {
	Translations$stats$taste$traits$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'All formats'
	String get all_formats => 'All formats';

	/// en: 'Anime focus'
	String get anime_focus => 'Anime focus';

	/// en: 'Auteur cinema'
	String get auteur_cinema => 'Auteur cinema';

	/// en: 'Chapter hunter'
	String get chapter_hunter => 'Chapter hunter';

	/// en: 'Complex plotlines'
	String get complex_plotlines => 'Complex plotlines';

	/// en: 'Cozy vibes'
	String get cozy_vibes => 'Cozy vibes';

	/// en: 'Deep immersion'
	String get deep_immersion => 'Deep immersion';

	/// en: 'Depth over speed'
	String get depth_over_speed => 'Depth over speed';

	/// en: 'Directorial style'
	String get directorial_style => 'Directorial style';

	/// en: 'Dreamer'
	String get dreamer => 'Dreamer';

	/// en: 'Eclectic appetite'
	String get eclectic_appetite => 'Eclectic appetite';

	/// en: 'Expansive horizons'
	String get expansive_horizons => 'Expansive horizons';

	/// en: 'Fighting spirit'
	String get fighting_spirit => 'Fighting spirit';

	/// en: 'Finisher'
	String get finisher => 'Finisher';

	/// en: 'Genres of the future'
	String get future_genres => 'Genres of the future';

	/// en: 'Generous marks'
	String get generous_marks => 'Generous marks';

	/// en: 'Grim realism'
	String get grim_realism => 'Grim realism';

	/// en: 'High standards'
	String get high_standards => 'High standards';

	/// en: 'High tempo'
	String get high_tempo => 'High tempo';

	/// en: 'Honest reviews'
	String get honest_reviews => 'Honest reviews';

	/// en: 'Infinite backlog'
	String get infinite_backlog => 'Infinite backlog';

	/// en: 'Intentional curation'
	String get intentional_curation => 'Intentional curation';

	/// en: 'Interactive focus'
	String get interactive_focus => 'Interactive focus';

	/// en: 'Iron focus'
	String get iron_focus => 'Iron focus';

	/// en: 'Kinetic spectacle'
	String get kinetic_spectacle => 'Kinetic spectacle';

	/// en: 'Manhwa connoisseur'
	String get manhwa_connoisseur => 'Manhwa connoisseur';

	/// en: 'Mechanics master'
	String get mechanics_master => 'Mechanics master';

	/// en: 'Mindful pace'
	String get mindful_pace => 'Mindful pace';

	/// en: 'Mindful reading'
	String get mindful_reading => 'Mindful reading';

	/// en: 'Never DNFs'
	String get no_dnf => 'Never DNFs';

	/// en: 'No genre limits'
	String get no_genre_limits => 'No genre limits';

	/// en: 'Open heart'
	String get open_heart => 'Open heart';

	/// en: 'Philosophical nuance'
	String get philosophical_nuance => 'Philosophical nuance';

	/// en: 'Power of prose'
	String get power_of_prose => 'Power of prose';

	/// en: 'Psychological depth'
	String get psychological_depth => 'Psychological depth';

	/// en: 'Pure enthusiasm'
	String get pure_enthusiasm => 'Pure enthusiasm';

	/// en: 'Rich imagination'
	String get rich_imagination => 'Rich imagination';

	/// en: 'Sakuga lover'
	String get sakuga_lover => 'Sakuga lover';

	/// en: 'Season binger'
	String get season_binger => 'Season binger';

	/// en: 'Serial enthusiast'
	String get serial_enthusiast => 'Serial enthusiast';

	/// en: 'Stress-free comfort'
	String get stress_free_comfort => 'Stress-free comfort';

	/// en: 'Studio connoisseur'
	String get studio_connoisseur => 'Studio connoisseur';

	/// en: 'Tech and space'
	String get tech_and_space => 'Tech and space';

	/// en: 'Treasure hunter'
	String get treasure_hunter => 'Treasure hunter';

	/// en: 'Uncompromising taste'
	String get uncompromising_taste => 'Uncompromising taste';

	/// en: 'Visual language'
	String get visual_language => 'Visual language';

	/// en: 'Visual pacing'
	String get visual_pacing => 'Visual pacing';

	/// en: 'Warmhearted tales'
	String get warmhearted_tales => 'Warmhearted tales';
}

// Path: importModal.preview.statuses.game
class Translations$importModal$preview$statuses$game$en {
	Translations$importModal$preview$statuses$game$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Playing'
	String get inProgress => 'Playing';

	/// en: 'Completed'
	String get completed => 'Completed';

	/// en: 'Plan to play'
	String get planned => 'Plan to play';

	/// en: 'On hold'
	String get onHold => 'On hold';

	/// en: 'Dropped'
	String get dropped => 'Dropped';
}

// Path: importModal.preview.statuses.video
class Translations$importModal$preview$statuses$video$en {
	Translations$importModal$preview$statuses$video$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Watching'
	String get inProgress => 'Watching';

	/// en: 'Watched'
	String get completed => 'Watched';

	/// en: 'Plan to watch'
	String get planned => 'Plan to watch';

	/// en: 'On hold'
	String get onHold => 'On hold';

	/// en: 'Dropped'
	String get dropped => 'Dropped';
}

// Path: importModal.preview.statuses.reading
class Translations$importModal$preview$statuses$reading$en {
	Translations$importModal$preview$statuses$reading$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Reading'
	String get inProgress => 'Reading';

	/// en: 'Read'
	String get completed => 'Read';

	/// en: 'Plan to read'
	String get planned => 'Plan to read';

	/// en: 'On hold'
	String get onHold => 'On hold';

	/// en: 'Dropped'
	String get dropped => 'Dropped';
}

// Path: importModal.preview.statuses.mixed
class Translations$importModal$preview$statuses$mixed$en {
	Translations$importModal$preview$statuses$mixed$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Reading / Watching'
	String get inProgress => 'Reading / Watching';

	/// en: 'Completed'
	String get completed => 'Completed';

	/// en: 'Planned'
	String get planned => 'Planned';

	/// en: 'On hold'
	String get onHold => 'On hold';

	/// en: 'Dropped'
	String get dropped => 'Dropped';
}

// Path: stats.taste.personas.action_junkie
class Translations$stats$taste$personas$action_junkie$en {
	Translations$stats$taste$personas$action_junkie$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Action, shounen, and thriller titles make up the core of your library.'
	String get description => 'Action, shounen, and thriller titles make up the core of your library.';

	/// en: 'Action Junkie'
	String get title => 'Action Junkie';

	List<String> get traits => [
		'High tempo',
		'Kinetic spectacle',
		'Fighting spirit',
	];
}

// Path: stats.taste.personas.archivist
class Translations$stats$taste$personas$archivist$en {
	Translations$stats$taste$personas$archivist$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Your collection is balanced without leaning heavily toward a single genre or format.'
	String get description => 'Your collection is balanced without leaning heavily toward a single genre or format.';

	/// en: 'Thoughtful Archivist'
	String get title => 'Thoughtful Archivist';

	List<String> get traits => [
		'Mindful pace',
		'Depth over speed',
		'Intentional curation',
	];
}

// Path: stats.taste.personas.bookworm
class Translations$stats$taste$personas$bookworm$en {
	Translations$stats$taste$personas$bookworm$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Books account for the largest share of your time and completed titles.'
	String get description => 'Books account for the largest share of your time and completed titles.';

	/// en: 'Literary Bookworm'
	String get title => 'Literary Bookworm';

	List<String> get traits => [
		'Power of prose',
		'Mindful reading',
		'Rich imagination',
	];
}

// Path: stats.taste.personas.cinephile
class Translations$stats$taste$personas$cinephile$en {
	Translations$stats$taste$personas$cinephile$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Feature films make up the largest share of your watch time.'
	String get description => 'Feature films make up the largest share of your watch time.';

	/// en: 'Cinephile Connoisseur'
	String get title => 'Cinephile Connoisseur';

	List<String> get traits => [
		'Visual language',
		'Auteur cinema',
		'Directorial style',
	];
}

// Path: stats.taste.personas.cozy_hedonist
class Translations$stats$taste$personas$cozy_hedonist$en {
	Translations$stats$taste$personas$cozy_hedonist$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Slice of life, comedy, and romance are your most frequent genres.'
	String get description => 'Slice of life, comedy, and romance are your most frequent genres.';

	/// en: 'Cozy Hedonist'
	String get title => 'Cozy Hedonist';

	List<String> get traits => [
		'Cozy vibes',
		'Warmhearted tales',
		'Stress-free comfort',
	];
}

// Path: stats.taste.personas.critic
class Translations$stats$taste$personas$critic$en {
	Translations$stats$taste$personas$critic$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Your scores are stricter than average, with top marks reserved for a few titles.'
	String get description => 'Your scores are stricter than average, with top marks reserved for a few titles.';

	/// en: 'Strict Critic'
	String get title => 'Strict Critic';

	List<String> get traits => [
		'High standards',
		'Honest reviews',
		'Uncompromising taste',
	];
}

// Path: stats.taste.personas.dark_philosopher
class Translations$stats$taste$personas$dark_philosopher$en {
	Translations$stats$taste$personas$dark_philosopher$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Psychological, philosophical, and dark stories dominate your library.'
	String get description => 'Psychological, philosophical, and dark stories dominate your library.';

	/// en: 'Seinen Philosopher'
	String get title => 'Seinen Philosopher';

	List<String> get traits => [
		'Grim realism',
		'Psychological depth',
		'Philosophical nuance',
	];
}

// Path: stats.taste.personas.enthusiast
class Translations$stats$taste$personas$enthusiast$en {
	Translations$stats$taste$personas$enthusiast$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'You give high scores to most of the titles you finish.'
	String get description => 'You give high scores to most of the titles you finish.';

	/// en: 'Generous Enthusiast'
	String get title => 'Generous Enthusiast';

	List<String> get traits => [
		'Pure enthusiasm',
		'Generous marks',
		'Open heart',
	];
}

// Path: stats.taste.personas.gamer
class Translations$stats$taste$personas$gamer$en {
	Translations$stats$taste$personas$gamer$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Video games take up the largest share of your tracked time.'
	String get description => 'Video games take up the largest share of your tracked time.';

	/// en: 'Hardcore Gamer'
	String get title => 'Hardcore Gamer';

	List<String> get traits => [
		'Deep immersion',
		'Mechanics master',
		'Interactive focus',
	];
}

// Path: stats.taste.personas.manga_reader
class Translations$stats$taste$personas$manga_reader$en {
	Translations$stats$taste$personas$manga_reader$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Manga and manhwa make up the core focus of your library.'
	String get description => 'Manga and manhwa make up the core focus of your library.';

	/// en: 'Manga Digger'
	String get title => 'Manga Digger';

	List<String> get traits => [
		'Chapter hunter',
		'Manhwa connoisseur',
		'Visual pacing',
	];
}

// Path: stats.taste.personas.omnivore
class Translations$stats$taste$personas$omnivore$en {
	Translations$stats$taste$personas$omnivore$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'You split your time evenly across games, movies, series, books, and manga.'
	String get description => 'You split your time evenly across games, movies, series, books, and manga.';

	/// en: 'Cultural Omnivore'
	String get title => 'Cultural Omnivore';

	List<String> get traits => [
		'All formats',
		'No genre limits',
		'Eclectic appetite',
	];
}

// Path: stats.taste.personas.otaku
class Translations$stats$taste$personas$otaku$en {
	Translations$stats$taste$personas$otaku$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Anime makes up a significant share of your watch time.'
	String get description => 'Anime makes up a significant share of your watch time.';

	/// en: 'Anime Cinephile'
	String get title => 'Anime Cinephile';

	List<String> get traits => [
		'Anime focus',
		'Studio connoisseur',
		'Sakuga lover',
	];
}

// Path: stats.taste.personas.perfectionist
class Translations$stats$taste$personas$perfectionist$en {
	Translations$stats$taste$personas$perfectionist$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'You finish the vast majority of the titles you start.'
	String get description => 'You finish the vast majority of the titles you start.';

	/// en: 'Perfectionist Completer'
	String get title => 'Perfectionist Completer';

	List<String> get traits => [
		'Finisher',
		'Never DNFs',
		'Iron focus',
	];
}

// Path: stats.taste.personas.serial_binger
class Translations$stats$taste$personas$serial_binger$en {
	Translations$stats$taste$personas$serial_binger$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'TV series and multi-season stories account for most of your watch time.'
	String get description => 'TV series and multi-season stories account for most of your watch time.';

	/// en: 'Serial Binger'
	String get title => 'Serial Binger';

	List<String> get traits => [
		'Season binger',
		'Complex plotlines',
		'Serial enthusiast',
	];
}

// Path: stats.taste.personas.tsundoku_master
class Translations$stats$taste$personas$tsundoku_master$en {
	Translations$stats$taste$personas$tsundoku_master$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Your planned backlog is substantially larger than your completed list.'
	String get description => 'Your planned backlog is substantially larger than your completed list.';

	/// en: 'Tsundoku Master'
	String get title => 'Tsundoku Master';

	List<String> get traits => [
		'Infinite backlog',
		'Treasure hunter',
		'Dreamer',
	];
}

// Path: stats.taste.personas.visionary
class Translations$stats$taste$personas$visionary$en {
	Translations$stats$taste$personas$visionary$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sci-fi and cyberpunk lead the genres in your collection.'
	String get description => 'Sci-fi and cyberpunk lead the genres in your collection.';

	/// en: 'Futurist Visionary'
	String get title => 'Futurist Visionary';

	List<String> get traits => [
		'Future genres',
		'Tech and space',
		'Expansive horizons',
	];
}

/// The flat map containing all translations for locale <en>.
/// Only for edge cases! For simple maps, use the map function of this library.
///
/// The Dart AOT compiler has issues with very large switch statements,
/// so the map is split into smaller functions (512 entries each).
extension on Translations {
	dynamic _flatMapFunction(String path) {
		return switch (path) {
			'activity.unknownOutcome' => 'Outcome unknown. Refresh your library.',
			'activity.cancel' => 'Cancel task',
			'activity.cancelAria' => ({required String title}) => 'Cancel sync of "${title}"',
			'activity.cancelled' => 'Cancelled',
			'activity.completed' => 'Done',
			'activity.coverMissing' => 'Cover not found',
			'activity.empty' => 'No active tasks',
			'activity.emptyHint' => 'Add a title from search — its sync progress will show up here.',
			'activity.failed' => 'Failed',
			'activity.label' => 'Background processes',
			'activity.loadingCover' => 'Loading cover…',
			'activity.loadingSeasons' => 'Loading seasons…',
			'activity.open' => 'Open background processes',
			'activity.queued' => 'Queued',
			'activity.rateLimitsRefresh' => 'Refresh rate limits',
			'activity.rateLimitsTitle' => 'API Rate Limits',
			'activity.rateLimitsUnlimited' => 'Unlimited',
			'activity.remaining' => ({required num remaining, required num limit}) => 'Remaining: ${remaining} / ${limit}',
			'activity.resetInSeconds' => ({required num sec}) => 'Reset in ${sec}s',
			'activity.resetReady' => 'Reset ready',
			'activity.syncing' => 'Syncing',
			'activity.timedOut' => 'Task timed out',
			'activity.timeoutError' => 'The task exceeded its time limit',
			'appearance.showSecret' => 'Show secret',
			'appearance.hideSecret' => 'Hide secret',
			'appearance.increaseValue' => 'Increase value',
			'appearance.decreaseValue' => 'Decrease value',
			'appearance.device' => 'On this device',
			'appearance.preview' => 'Preview · unsaved changes',
			'appearance.discardTitle' => 'Discard appearance changes?',
			'appearance.discard' => 'Discard changes',
			'appearance.keepEditing' => 'Keep editing',
			'appearance.resetVisual' => 'Reset appearance',
			'appearance.apply' => 'Apply',
			'appearance.saved' => 'Appearance saved',
			'appearance.failed' => 'Appearance could not be saved. Try again or cancel to restore the previous settings.',
			'appearance.replaceTitle' => 'Replace appearance settings?',
			'appearance.replaceWarning' => 'This version cannot read your saved appearance. Applying changes will replace those settings on this device.',
			'appearance.replace' => 'Replace settings',
			'appearance.brightness' => 'Brightness',
			'appearance.light' => 'Light',
			'appearance.dark' => 'Dark',
			'appearance.system' => 'System',
			'appearance.effective' => ({required Object value}) => 'In use now · ${value}',
			'appearance.surface' => 'Surfaces',
			'appearance.neutral' => 'Neutral',
			'appearance.tinted' => 'Tinted',
			'appearance.black' => 'Deep black',
			'appearance.darkOnly' => 'Deep black uses neutral surfaces in light mode.',
			'appearance.rememberBlack' => 'Neutral now. Deep black will return in dark mode.',
			'appearance.palette' => 'Palette',
			'appearance.paired' => 'Preview with each palette’s own accent',
			'appearance.graphite' => 'Graphite',
			'appearance.lightGreen' => 'Lime',
			'appearance.logisticOne' => 'Steel Blue',
			'appearance.openprofile' => 'Amber',
			'appearance.qrafthive' => 'Copper',
			'appearance.raspberry' => 'Raspberry',
			'appearance.tiesen' => 'Cobalt',
			'appearance.catppuccin' => 'Catppuccin',
			'appearance.fjord' => 'Fjord',
			'appearance.sand' => 'Sand',
			'appearance.evergreen' => 'Pine',
			'appearance.monochrome' => 'Monochrome',
			'appearance.darkFlavor' => 'Dark flavor',
			'appearance.latte' => 'Light mode uses Latte',
			'appearance.frappe' => 'Frappé',
			'appearance.macchiato' => 'Macchiato',
			'appearance.mocha' => 'Mocha',
			'appearance.custom' => 'Custom',
			'appearance.paletteDefault' => 'Choose Palette to restore its accent.',
			'appearance.unavailable' => 'System color unavailable. Using the palette accent.',
			'appearance.color' => 'Custom color',
			'appearance.inactiveColor' => 'Custom color · inactive',
			'appearance.switchColorHint' => 'Editing this color switches the accent to Custom.',
			'appearance.colorHint' => 'Choose a swatch or enter #RRGGBB.',
			'appearance.legacyHint' => 'Graphite replaces the old default. To keep the former indigo, enter #473BB8.',
			'appearance.invalid' => 'Enter # followed by six HEX digits.',
			'appearance.hex' => 'HEX color',
			'appearance.swatch' => ({required Object value}) => 'Use ${value}',
			'appearance.effectiveColor' => ({required Object value}) => 'Effective accent · ${value}',
			'appearance.picker' => 'Customize color',
			'appearance.red' => 'Red',
			'appearance.green' => 'Green',
			'appearance.blue' => 'Blue',
			'appearance.artwork' => 'Artwork colors',
			'appearance.artworkHint' => 'Only affects media details.',
			'appearance.artworkSample' => 'Detail preview',
			'appearance.density' => 'Density',
			'appearance.compact' => 'Compact',
			'appearance.standard' => 'Standard',
			'appearance.comfortable' => 'Comfortable',
			'appearance.motion' => 'Motion',
			'appearance.motionHint' => 'Device limits always apply.',
			'appearance.reduced' => 'Reduced',
			'arrowsFlow.back' => 'Back — Alt+←',
			'arrowsFlow.forward' => 'Forward — Alt+→',
			'backgroundJobs.banner' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} title found where the match algorithm is not fully confident', other: 'Titles found where the match algorithm is not fully confident: ${count}', zero: 'No titles require match verification', ), 
			'backgroundJobs.candidateCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} option', other: '${count} options', ), 
			'backgroundJobs.choose' => 'Choose',
			'backgroundJobs.close' => 'Close',
			'backgroundJobs.delete' => 'Delete',
			'backgroundJobs.deletedToast' => 'Title removed from the library',
			'backgroundJobs.details' => 'Details',
			'backgroundJobs.duplicateIntro' => ({required String incoming, required String existing}) => 'Possible duplicate: the incoming title "${incoming}" matches the existing "${existing}". Merge them to keep both sources in one card.',
			'backgroundJobs.duplicateKeep' => 'Keep as separate entry',
			'backgroundJobs.duplicateKeepToast' => 'The title was kept as a separate entry.',
			'backgroundJobs.duplicateMerge' => 'Merge sources',
			'backgroundJobs.duplicateMergeToast' => 'Sources merged: the duplicate was removed, its data moved to the existing title.',
			'backgroundJobs.findManually' => 'Find manually',
			'backgroundJobs.franchiseSuggestions' => 'Franchise suggestions',
			'backgroundJobs.franchiseRelationsJob' => 'Fetch franchise relations',
			'backgroundJobs.metadataMatches' => 'Metadata matches',
			'backgroundJobs.proposedFranchise' => 'Proposed group',
			'backgroundJobs.existingFranchise' => 'Existing group',
			'backgroundJobs.franchiseTarget' => ({required Object title}) => 'Add to ${title}',
			'backgroundJobs.combineFranchise' => 'Group together',
			'backgroundJobs.doNotCombineFranchise' => 'Keep separate',
			'backgroundJobs.gotoReview' => 'Go to review →',
			'backgroundJobs.hotkeysHint' => '1–4 — choose · S or Space — skip · Delete — delete',
			'backgroundJobs.keepAll' => 'Keep all as is',
			'backgroundJobs.keepAllHelp' => 'Leave all titles unlinked',
			'backgroundJobs.keepAsIs' => 'Keep as is',
			'backgroundJobs.keptToast' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} title left unlinked.', other: '${count} titles left unlinked.', zero: 'No titles left unlinked.', ), 
			'backgroundJobs.listSearchPlaceholder' => 'Search the list…',
			'backgroundJobs.matchScore' => ({required num score}) => '${score}% match',
			'backgroundJobs.noCandidates' => 'No exact matches found. Use the "Find manually" button or keep the entry as is.',
			'backgroundJobs.noListResults' => 'Nothing found',
			'backgroundJobs.openProcesses' => 'Open background processes',
			'backgroundJobs.openWindow' => 'Open processes window',
			'backgroundJobs.pendingCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: 'Needs review: ${count}', other: 'Needs review: ${count}', zero: 'Needs review: ${count}', ), 
			'backgroundJobs.progress' => ({required num current, required num total}) => 'Progress: ${current} / ${total}',
			'backgroundJobs.progressPercentFailed' => ({required String percent}) => 'Failed · ${percent}%',
			'backgroundJobs.refineBadge' => 'Review',
			'backgroundJobs.remainingMin' => ({required num min}) => '~${min} min remaining',
			'backgroundJobs.resolveAllPriority' => 'Auto-pick by priority',
			'backgroundJobs.resolveAllPriorityHelp' => ({required num score}) => 'Automatically link matches scoring ${score}% or higher',
			'backgroundJobs.resolvedAsyncToast' => 'Choice saved. Data refreshes in the background.',
			'backgroundJobs.resolvedByPriorityToast' => ({required num applied, required num skipped}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(applied, one: 'Applied ${applied} match automatically. Skipped titles with weak matches: ${skipped}.', other: 'Applied ${applied} matches automatically. Skipped titles with weak matches: ${skipped}.', zero: 'Applied 0 matches automatically. Skipped titles with weak matches: ${skipped}.', ), 
			'backgroundJobs.resolvedToast' => ({required String title}) => '"${title}" was linked to the chosen source.',
			'backgroundJobs.searchPlaceholder' => 'Search by title or paste direct link (AniList, Shikimori, MangaDex...)',
			'backgroundJobs.skipNext' => 'Skip (next)',
			'backgroundJobs.suggestions' => 'Manual search results',
			'backgroundJobs.tabQueue' => 'Task queue',
			'backgroundJobs.tabReview' => 'Needs review',
			'backgroundJobs.throttleNotice' => 'Enrichment runs with safe pauses (2.5 s between titles) so AniList, MangaDex and Shikimori never ban your IP for request spam. The process runs autonomously in the background — you can close this window and keep using the tracker.',
			'backgroundJobs.attachReliableMatches' => 'Automatically link reliable matches (score ≥ 50)',
			'backgroundJobs.keepAllWithoutLink' => 'Keep all as is without linking',
			'backgroundJobs.keepWithoutLink' => 'Keep as is without linking',
			'backgroundJobs.candidateDetailsHint' => 'Click for details',
			'backgroundJobs.deleteFromLibrary' => 'Remove the title from the library',
			'backgroundJobs.searchRussianTitle' => 'Search by Russian title',
			'backgroundJobs.searchRomajiTitle' => 'Search by Latin title / romaji',
			'backgroundJobs.episodeAbbreviation' => 'ep.',
			'backgroundJobs.chapterAbbreviation' => 'ch.',
			'calendarFlow.deadlinesFailed' => 'Couldn’t refresh catch-up deadlines. Counts may be out of date.',
			'card.chapters' => ({required num total, required num current}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total, one: '${current} / ${total} ch.', other: '${current} / ${total} ch.', zero: '${current} / — ch.', ), 
			'card.chaptersTotal' => ({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total, one: '${total} ch.', other: '${total} ch.', zero: '— ch.', ), 
			'card.confirmDelete' => ({required String title}) => 'Delete “${title}”?',
			'card.copiedToast' => 'Copied!',
			'card.decrement' => 'Decrease progress',
			'card.deleteAria' => ({required String title}) => 'Delete ${title}',
			'card.episodes' => ({required num total, required num current}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total, one: '${current} / ${total} ep.', other: '${current} / ${total} ep.', zero: '${current} / — ep.', ), 
			'card.episodesTotal' => ({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total, one: '${total} ep.', other: '${total} ep.', zero: '— ep.', ), 
			'card.hours' => ({required num hours}) => '${hours} h',
			'card.increment' => 'Increase progress',
			'card.movie' => ({required num minutes}) => '${minutes} min',
			'card.openDetails' => ({required String title}) => 'Open ${title}',
			'card.pages' => ({required num current, required num total}) => '${current} / ${total} pp.',
			'card.pagesTotal' => ({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total, one: '${total} pp.', other: '${total} pp.', zero: '—', ), 
			'card.volume' => ({required num volume}) => 'Volume ${volume}',
			'chronicleCycles.editHint' => 'To inspect or correct a cycle, open its title and choose History and repeats.',
			'chronicleCycles.more' => 'Showing part of the timeline. Load more entries',
			'closeAppModal.apply' => 'Apply',
			'closeAppModal.backgroundDescription' => 'The interface closes, the server keeps running in the background, and the tray icon stays.',
			'closeAppModal.backgroundTitle' => 'Minimize to tray',
			'closeAppModal.backgroundToast' => 'Tsundoku runs in the background — see the tray icon. You can close this tab.',
			'closeAppModal.cancel' => 'Cancel',
			'closeAppModal.confirmExit' => 'Exit',
			'closeAppModal.confirmTray' => 'Minimize',
			'closeAppModal.exitDescription' => 'Stops the server, closes the window, and removes the tray icon.',
			'closeAppModal.exitTitle' => 'Exit Tsundoku completely',
			'closeAppModal.forcePromptHint' => 'This choice applies once. The window close button still follows Settings → App.',
			'closeAppModal.rememberChoice' => 'Remember my choice',
			'closeAppModal.stoppedDescription' => 'You can close this tab',
			'closeAppModal.stoppedTitle' => 'Tsundoku has stopped',
			'closeAppModal.title' => 'Tsundoku Power',
			'common.add' => 'Add',
			'common.adding' => 'Adding…',
			'common.back' => 'Back',
			'common.cancel' => 'Cancel',
			'common.close' => 'Close',
			'common.collapse' => 'Collapse',
			'common.comingSoon' => 'Coming soon',
			'common.copied' => 'Copied!',
			'common.copy' => 'Copy',
			'common.delete' => 'Delete',
			'common.details' => 'Details',
			'common.expand' => 'Expand',
			'common.loading' => 'Loading…',
			'common.noData' => 'No data yet',
			'common.retry' => 'Retry',
			'common.save' => 'Save',
			'common.searchShortcut' => 'Ctrl K',
			'common.saving' => 'Saving…',
			'common.openInBrowser' => 'Open in browser',
			'common.openTrailerInBrowser' => 'Open trailer in browser',
			'common.trailerFrameTitle' => ({required String title}) => 'Trailer — ${title}',
			'confirmDialog.cancel' => 'Cancel',
			'confirmDialog.confirm' => 'Confirm',
			'confirmDialog.irreversible' => 'This action cannot be undone.',
			'confirmDialog.rememberForever' => 'Remember my choice',
			'confirmDialog.rememberHour' => 'Remember for 1 hour',
			'contextMenu.backgroundJobs' => 'Background jobs',
			'contextMenu.consoleLogs' => 'Console logs',
			'contextMenu.copy' => 'Copy',
			'contextMenu.copyCoverUrl' => 'Copy cover link',
			'contextMenu.copyImage' => 'Copy image to clipboard',
			'contextMenu.copyLink' => 'Copy link',
			'contextMenu.copyTitle' => 'Copy title',
			'contextMenu.coverHidden' => 'Cover blurred',
			'contextMenu.hideCover' => 'Hide cover (blur)',
			'contextMenu.showCover' => 'Show cover',
			'contextMenu.rating' => 'Rating',
			'contextMenu.linkCopied' => 'Link copied',
			'contextMenu.openDataDir' => 'Open data folder',
			'contextMenu.openInBrowser' => 'Open in browser (Zen)',
			'contextMenu.openLinkInBrowser' => 'Open link in browser',
			'contextMenu.openOnSource' => ({required String source}) => 'Open on ${source}',
			'contextMenu.openTitleFolder' => 'Open title folder',
			'contextMenu.posterMissing' => 'Local poster file not found',
			'contextMenu.randomTitle' => 'Random title',
			'contextMenu.reloadPage' => 'Reload page',
			'contextMenu.revealPoster' => 'Reveal poster file in file manager',
			'contextMenu.revealed' => 'Revealed in file manager',
			'contextMenu.savePosterAs' => 'Save poster as…',
			'contextMenu.searchExternal' => 'Search external source',
			'contextMenu.searchInLibrary' => 'Search in library',
			'contextMenu.title' => 'Context menu',
			'controlsFlow.inheritCoverBlur' => 'Use source blur setting',
			'coversModal.activeBadge' => 'Active',
			'coversModal.addAction' => 'Add',
			'coversModal.addByUrl' => 'URL',
			'coversModal.addCover' => 'Add cover',
			'coversModal.addCoverWithCount' => ({required int count}) => 'Add cover (${count})',
			'coversModal.addedAt' => 'Added',
			'coversModal.cancel' => 'Cancel',
			'coversModal.chooseFile' => 'Choose image',
			'coversModal.close' => 'Close',
			'coversModal.coverAdded' => 'Cover added',
			'coversModal.coverDeleted' => 'Cover deleted',
			'coversModal.coverSelected' => 'Cover selected',
			'coversModal.coverUploaded' => 'Cover uploaded',
			'coversModal.delete' => 'Delete',
			'coversModal.deleteConfirm' => 'Delete this cover?',
			'coversModal.deleteConfirmBtn' => 'Delete',
			'coversModal.deleteShortConfirm' => 'Delete?',
			'coversModal.downloading' => 'Downloading…',
			'coversModal.fetchVolumes' => 'Volume covers',
			'coversModal.fetchingVolumes' => 'Fetching volumes…',
			'coversModal.noCovers' => 'No saved covers',
			'coversModal.openCovers' => 'Covers',
			'coversModal.select' => 'Select',
			'coversModal.selected' => 'Selected',
			'coversModal.setAsActive' => 'Set as active',
			'coversModal.source' => 'Source',
			'coversModal.title' => 'Manage covers',
			'coversModal.uploadFile' => 'File',
			'coversModal.uploading' => 'Uploading…',
			'coversModal.urlPlaceholder' => 'https://example.com/cover.jpg',
			'coversModal.volumesLoaded' => 'Volume covers loaded',
			'createModal.invalidScore' => 'Enter a score from 1 to 10 or leave it blank.',
			'createModal.detailLoadFailed' => 'Could not load the details for editing.',
			'createModal.actions.cancel' => 'Cancel',
			'createModal.actions.saving' => 'Saving…',
			'createModal.actions.submitAdd' => 'Add',
			'createModal.actions.submitSave' => 'Save',
			'createModal.addSeason' => 'Add season',
			'createModal.altTitlesModule.add' => 'Add',
			'createModal.altTitlesModule.cancel' => 'Cancel',
			'createModal.altTitlesModule.empty' => 'No alternative titles yet',
			'createModal.altTitlesModule.quickAddPlaceholder' => 'Title 1 / Title 2',
			'createModal.altTitlesModule.remove' => 'Delete',
			'createModal.editTitle' => 'Edit Media',
			'createModal.episodesCountLabel' => ({required int count}) => 'Episodes: ${count}',
			'createModal.eyebrow' => 'New entry',
			'createModal.eyebrowEdit' => 'Editing',
			'createModal.fields.altTitles' => 'Alternative titles',
			'createModal.fields.author' => 'Author',
			'createModal.fields.bookFormats.audiobook' => 'Audiobook',
			'createModal.fields.bookFormats.book' => 'Standard Book',
			'createModal.fields.bookFormats.comics' => 'Comics',
			'createModal.fields.bookFormats.ebook' => 'E-book',
			'createModal.fields.bookFormats.light_novel' => 'Light Novel',
			'createModal.fields.bookFormats.web_novel' => 'Web Novel',
			'createModal.fields.coverUrl' => 'Cover',
			'createModal.fields.currentVolume' => 'Current volume',
			'createModal.fields.durationMinutes' => 'Duration (min.)',
			'createModal.fields.episodes' => 'Episodes',
			'createModal.fields.finishedAt' => 'Finished at',
			'createModal.fields.format' => 'Format',
			'createModal.fields.hoursPlayed' => 'Hours',
			'createModal.fields.isAnime' => 'Is it anime?',
			'createModal.fields.network' => 'Network',
			'createModal.fields.notes' => 'Notes',
			'createModal.fields.platform' => 'Platform',
			'createModal.fields.score' => 'Score',
			'createModal.fields.season' => 'Season',
			'createModal.fields.startedAt' => 'Started at',
			'createModal.fields.studio' => 'Studio',
			'createModal.fields.title' => 'Title',
			'createModal.fields.totalChapters' => 'Chapters',
			'createModal.fields.totalPages' => 'Pages',
			'createModal.fields.totalVolumes' => 'Volumes',
			'createModal.fields.type' => 'Type',
			'createModal.imagesModule.createModeHint' => 'File upload and the cover gallery become available after the entry is created',
			'createModal.imagesModule.dropHere' => 'Click or drop images here',
			'createModal.imagesModule.multiUrlsPlaceholder' => 'https://… (one URL per line)',
			'createModal.modules.altTitles' => 'Alternative titles',
			'createModal.modules.base' => 'Basics',
			'createModal.modules.category' => 'Category',
			'createModal.modules.images' => 'Covers & images',
			'createModal.modules.main' => 'Basics & category',
			'createModal.modules.notes' => 'Notes',
			'createModal.modules.quotes' => 'Quotes & highlights',
			'createModal.placeholders.author' => 'Author',
			'createModal.placeholders.network' => 'Streaming service or TV channel',
			'createModal.placeholders.notes' => 'Personal notes',
			'createModal.placeholders.platform' => 'PC, PlayStation, Switch',
			'createModal.placeholders.season' => 'Season title',
			'createModal.placeholders.studio' => 'Studio',
			'createModal.placeholders.title' => 'For example, The Witcher 3',
			'createModal.removeSeason' => 'Delete',
			'createModal.seasonNumber' => ({required int number}) => 'Season ${number}',
			'createModal.seasonNumberWithTitle' => ({required int number, required String title}) => 'Season ${number} — ${title}',
			'createModal.seasonsReadonly' => 'Seasons are edited on the show\'s page',
			'createModal.title' => 'Add media',
			'createModal.validation.coverUrlInvalid' => 'Cover: an http(s) link or a local path, e.g. /media-assets/...',
			'createModal.validation.titleRequired' => 'Please provide a title.',
			'createModal.workspaceWindow.collapse' => 'Collapse',
			'createModal.workspaceWindow.expand' => 'Expand',
			'creator.author' => 'Author',
			'creator.averageScore' => 'Average score',
			'creator.completedOf' => ({required num completed, required num total}) => 'Completed: ${completed} of ${total}',
			'creator.developer' => 'Developer',
			'creator.director' => 'Director',
			'creator.inLibrary' => 'In your library',
			'creator.loading' => 'Loading creator stats…',
			'creator.mangaka' => 'Mangaka',
			'creator.network' => 'Network',
			'creator.noCreator' => 'Creator information is not available yet',
			'creator.noOtherItems' => 'This is the only work by this creator in your library',
			'creator.otherWorks' => 'Other works in your library',
			'creator.searchMore' => 'Search for more works',
			'creator.staffHeading' => 'Staff',
			'creator.studio' => 'Studio',
			'creator.titlesCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} title', other: '${count} titles', zero: '0 titles', ), 
			'cycleStats.title' => 'Completions and repeats',
			'cycleStats.all' => 'All time',
			'cycleStats.year' => 'By year',
			'cycleStats.previous' => 'Previous year',
			'cycleStats.next' => 'Next year',
			'cycleStats.whole' => 'Whole year',
			'cycleStats.works' => 'Distinct works completed',
			'cycleStats.cycles' => 'Completed cycles',
			'cycleStats.repeated' => 'Repeat completions',
			'cycleStats.dropped' => 'Abandoned cycles',
			'cycleStats.unknown' => 'Completions without dates (all time)',
			'cycleStats.help' => 'Each work counts once per period. A repeat is a completion after an earlier finish, even in a different year. Undated finishes only count in All time.',
			'cycleStats.activity' => 'Activity across all cycles',
			'cycleStats.units' => 'Lifetime totals include unfinished and abandoned cycles. Only recorded counters are shown. Viewing time uses known runtimes. Steam hours count once per game.',
			'cycleStats.minutes' => 'Estimated viewing minutes',
			'cycleStats.volumes' => 'Volumes read',
			'cycleStats.manual' => 'Manual playtime (hours)',
			'cycleStats.steam' => 'Steam lifetime hours',
			'cycles.heading' => 'History and repeats',
			'cycles.read' => 'Read again',
			'cycles.watch' => 'Watch again',
			'cycles.play' => 'Play again',
			'cycles.watched' => 'Watched again',
			'cycles.current' => ({required num number}) => 'Current cycle ${number}',
			'cycles.latest' => ({required num number}) => 'Latest cycle ${number}',
			'cycles.past' => ({required num number}) => 'Cycle ${number}',
			'cycles.earlier' => 'Previous cycles',
			'cycles.readCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} completed reading', other: '${count} completed readings', ), 
			'cycles.watchCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} completed viewing', other: '${count} completed viewings', ), 
			'cycles.playCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} completed playthrough', other: '${count} completed playthroughs', ), 
			'cycles.includingRepeats' => ({required String summary}) => '${summary}, including repeats',
			'cycles.continueHint' => 'Update progress and status on the detail page.',
			'cycles.start' => 'Start date',
			'cycles.finish' => 'End date',
			'cycles.unknown' => 'Unknown',
			'cycles.clear' => ({required String label}) => 'Clear ${label}',
			'cycles.startHint' => 'The current cycle will move to history. Progress starts over and the active status changes to In progress. Current-status filters and existing goals may change.',
			'cycles.filmHint' => 'Save another completed viewing on the selected day. The earlier viewing stays in history.',
			'cycles.sameDay' => 'You already have a completion on this day. Confirm to count another one.',
			'cycles.editHint' => 'Only this past cycle will change. Changing dates or status can affect completion counts and annual goals.',
			'cycles.remove' => 'Remove latest repeat',
			'cycles.removeHint' => 'This removes the latest cycle and its progress. The previous cycle will become current. The work, notes and rating will stay.',
			'cycles.restore' => 'Will be restored',
			'cycles.undo' => 'Undo repeat',
			'cycles.saved' => 'Cycle saved',
			'cycles.removed' => 'Previous cycle restored',
			'cycles.older' => 'Older cycles',
			'cycles.newer' => 'Newer cycles',
			'cycles.correct' => ({required num number}) => 'Edit cycle ${number}',
			'cycles.noData' => 'Progress not recorded',
			'cycles.pages' => 'Pages',
			'cycles.volumes' => 'Volumes',
			'cycles.chapters' => 'Chapters',
			'cycles.episodes' => 'Episodes',
			'cycles.hours' => 'Hours played',
			'cycles.steam' => 'Cumulative hours (all playthroughs)',
			'cycles.duration' => 'Duration (min)',
			'cycles.episodeLength' => 'Episode duration (min)',
			'cycles.volume' => ({required num number}) => 'Volume ${number}',
			'cycles.season' => ({required num number}) => 'Season ${number}',
			'cycles.loadFailed' => 'Could not load cycle history.',
			'cycles.unknownWrite' => 'Could not confirm the change. Reload history before trying again.',
			'cycles.stale' => 'This work has changed. Check the latest history before editing again.',
			'cycles.invalid' => 'Check the progress and dates. Cycles must follow each other in order.',
			'cycles.reload' => 'Reload history',
			'cycles.unavailable' => 'History is unavailable. Check that the server supports repeats and that the work still exists.',
			'cycles.editing' => ({required num number}) => 'Edit past cycle ${number}',
			'cycles.denied' => 'This server did not allow the operation.',
			'cycles.bounds' => 'Enter a valid whole number',
			'cycles.dismissDraft' => 'Reload and discard draft',
			'detail.confirmProgressReset' => ({required Object title}) => 'Change the status of “${title}”?',
			'detail.progressResetWarning' => ({required Object progress}) => 'All tracked progress will be reset to zero. Current progress is ${progress}.',
			'detail.actionsMore' => 'More actions',
			'detail.actionsTitle' => 'Actions',
			'detail.activity' => 'Activity',
			'detail.activityModal.close' => 'Close',
			'detail.activityModal.deleteConfirmBtn' => 'Delete',
			'detail.activityModal.filterByDateLabel' => 'Filter by date:',
			'detail.addNoteHint' => '+ Add personal notes or impressions',
			'detail.addToLists' => 'Add to lists',
			'detail.addVolume' => 'Add volume',
			'detail.altTitlesLabel' => 'Alternative titles',
			'detail.altTitlesLess' => 'Show less',
			'detail.altTitlesMore' => ({required num count}) => '+${count} more',
			'detail.altTitlesTab' => ({required num count}) => 'Titles (${count})',
			'detail.applyScore' => 'Apply',
			'detail.autoRefreshCheckNow' => 'Check for updates',
			'detail.autoRefreshDefault' => 'Default',
			'detail.autoRefreshDisabled' => 'Disabled',
			'detail.autoRefreshDone' => 'Auto-check finished',
			'detail.autoRefreshFinished' => 'Release finished',
			'detail.autoRefreshFinishedHint' => 'Auto-check disabled',
			'detail.autoRefreshFixedInterval' => ({required num days}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(days, one: 'Every ${days} day', other: 'Every ${days} days', ), 
			'detail.autoRefreshHiatus' => 'On hiatus',
			'detail.autoRefreshInterval' => ({required num days}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(days, one: 'every ${days} day', other: 'every ${days} days', ), 
			'detail.autoRefreshSettings' => 'Configure auto-refresh',
			'detail.autoRefreshTitle' => 'Auto-refresh',
			'detail.backToLibrary' => 'Back',
			'detail.bannerCompleted' => 'All episodes watched',
			'detail.bannerNextEpisode' => 'Next episode',
			'detail.bannerNextEpisodeTag' => ({required int season, required int episode}) => 'Next episode S${season}E${episode}',
			'detail.byCriteria' => 'Detailed',
			'detail.cachedForDays' => 'Cached for 30 days',
			'detail.castTitle' => 'Cast',
			'detail.changeSource' => 'Change source',
			'detail.sourceChanged' => 'Source changed.',
			'detail.chaptersLabel' => 'Chapters',
			'detail.charactersTitle' => 'Characters',
			'detail.clearRating' => 'Clear',
			'detail.collapse' => 'Collapse',
			'detail.comboUseTyped' => ({required String value}) => 'Use “${value}”',
			'detail.compactViewTooltip' => 'Compact view',
			'detail.countryOfOrigin' => 'Country',
			'detail.currentTitleBadge' => 'Current title',
			'detail.detailedAverage' => 'Average',
			'detail.detailedAverageLabel' => 'Average:',
			'detail.detailedScoreTitle' => 'Detailed score',
			'detail.detailsTitle' => 'Details',
			'detail.durationLabel' => 'Runtime',
			'detail.endDateLabel' => 'End date',
			'detail.endedLabel' => 'Ended',
			'detail.episodeTitle' => ({required num episode}) => 'Episode ${episode}',
			'detail.episodesLabel' => 'Episodes',
			'detail.externalRating' => 'Database rating',
			'detail.externalRatingEmpty' => 'No data',
			'detail.eyebrow' => 'Media details',
			'detail.factsChapters' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} chapter', other: '${count} chapters', ), 
			'detail.factsEpisodes' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} episode', other: '${count} episodes', ), 
			'detail.factsHours' => ({required num count, required String displayCount}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${displayCount} hour', other: '${displayCount} hours', ), 
			'detail.factsMinPerEp' => ({required int minutes}) => '${minutes} min / ep',
			'detail.factsMinutes' => ({required int minutes}) => '${minutes} min',
			'detail.factsPages' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} page', other: '${count} pages', ), 
			'detail.factsVolumes' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} volume', other: '${count} volumes', ), 
			'detail.filesAttach' => 'Attach file',
			'detail.filesAttachFailed' => 'Failed to attach the file',
			'detail.filesAttached' => 'File attached',
			'detail.filesDelete' => 'Delete file',
			'detail.filesDeleteConfirm' => ({required String name}) => 'Delete the file “${name}” from disk?',
			'detail.filesDeleteConfirmBtn' => 'Delete',
			'detail.filesDeleteFailed' => 'Failed to delete the file',
			'detail.filesDeleted' => 'File deleted',
			'detail.filesDownload' => 'Download',
			'detail.filesDropHere' => 'Drop the file to attach it',
			'detail.filesEmpty' => 'No attached files yet. Drop a file here or click “Attach file”.',
			'detail.filesOpen' => 'Open in system app',
			'detail.filesOpenFailed' => 'Failed to open the file in a system app',
			'detail.filesOpened' => 'File opened in a system app',
			'detail.filesSizeBytes' => ({required num bytes}) => '${bytes} B',
			'detail.filesSizeKb' => ({required String size}) => '${size} KB',
			'detail.filesSizeMb' => ({required String size}) => '${size} MB',
			'detail.filesTitle' => 'Files & documents',
			'detail.filesUploading' => 'Uploading file…',
			'detail.fillMissing' => 'Fill missing data…',
			'detail.fillMissingCancel' => 'Cancel',
			'detail.fillMissingDone' => 'Empty fields filled from the source.',
			_ => null,
		} ?? switch (path) {
			'detail.fillMissingHint' => 'Only empty fields are filled from the chosen source. Anything already filled stays as is.',
			'detail.fillMissingRunning' => 'Filling gaps…',
			'detail.fillMissingSource' => 'Source',
			'detail.fillMissingSourcesFailed' => 'Could not load the source list.',
			'detail.fillMissingTitle' => 'Fill missing data',
			'detail.formatAnime' => 'Anime',
			'detail.formatBook' => 'Book',
			'detail.formatGame' => 'Game',
			'detail.formatLabel' => 'Format',
			'detail.formatManga' => 'Manga',
			'detail.formatMovie' => 'Movie',
			'detail.formatSeries' => 'Series',
			'detail.formats.manga' => 'Manga',
			'detail.formats.movie' => 'Movie',
			'detail.formats.music' => 'Music Video',
			'detail.formats.novel' => 'Light Novel',
			'detail.formats.ona' => 'ONA',
			'detail.formats.oneShot' => 'One-shot',
			'detail.formats.ova' => 'OVA',
			'detail.formats.special' => 'Special',
			'detail.formats.tv' => 'TV Series',
			'detail.franchisePart' => ({required num part}) => 'Part ${part}',
			'detail.franchisePrequel' => 'Prequel',
			'detail.franchiseSequel' => 'Sequel',
			'detail.franchiseTitle' => 'Franchise & timeline',
			'detail.galleryCopyFailed' => 'Failed to copy the image',
			'detail.galleryCopyImage' => 'Copy image to clipboard',
			'detail.galleryCopyUrl' => 'Copy link',
			'detail.galleryDelete' => 'Delete from gallery',
			'detail.galleryDeleteConfirm' => 'Remove this screenshot from the gallery?',
			'detail.galleryDeleteConfirmBtn' => 'Delete',
			'detail.galleryDeleteFailed' => 'Failed to delete the screenshot',
			'detail.galleryDeleted' => 'Screenshot deleted',
			'detail.galleryDownloadFailed' => 'Failed to download the image',
			'detail.galleryDownloadImage' => 'Download image',
			'detail.galleryEmpty' => 'The gallery is empty. Press Ctrl+V to paste a screenshot from the clipboard.',
			'detail.galleryImageCopied' => 'Image copied to the clipboard',
			'detail.galleryPasteHint' => 'Tip: paste a screenshot straight from the clipboard — Ctrl+V',
			'detail.galleryReveal' => 'Reveal file in explorer',
			'detail.galleryRevealFailed' => 'Failed to reveal the folder in the explorer',
			'detail.galleryScreenshotAdded' => 'Screenshot added to the gallery!',
			'detail.gallerySetCover' => 'Set as title cover',
			'detail.gallerySetCoverDone' => 'Cover updated',
			'detail.gallerySetCoverFailed' => 'Failed to set the cover',
			'detail.galleryUpload' => 'Upload image',
			'detail.galleryUploadFailed' => 'Failed to add the screenshot',
			'detail.galleryUploading' => 'Processing screenshot…',
			'detail.galleryUrlCopied' => 'Link copied',
			'detail.galleryViewFull' => 'Open in full size',
			'detail.genresLabel' => 'Genres',
			'detail.genresMore' => ({required num count}) => '+ ${count} more',
			'detail.groupAdaptations' => 'Adaptations & Manga',
			'detail.groupMain' => 'Main Story (Sequels & Prequels)',
			'detail.groupOthers' => 'Recaps & Others',
			'detail.groupSpinoffs' => 'Spin-offs & Side Stories',
			'detail.hideSupporting' => 'Hide supporting',
			'detail.historyTitle' => 'Your history',
			'detail.hoursLabel' => 'Time played',
			'detail.gameAchievements.title' => 'Achievements',
			'detail.gameAchievements.unlockedCountLabel' => ({required String title, required String count}) => '${title}, Unlocked: ${count}',
			'detail.gameAchievements.totalCountLabel' => ({required String title, required String count}) => '${title}, Total achievements: ${count}',
			'detail.gameAchievements.searchPlaceholder' => 'Search achievements by name and description...',
			'detail.gameAchievements.noResults' => 'No achievements found',
			'detail.gameAchievements.notLoaded' => 'Achievements not loaded. Refresh metadata to fetch them.',
			'detail.gameAchievements.clearAll' => 'Clear all',
			'detail.gameAchievements.clearAllTooltip' => 'Clear all achievements',
			'detail.gameAchievements.markAll' => 'Mark all',
			'detail.gameAchievements.markAllTooltip' => 'Mark all achievements',
			'detail.gameAchievements.sync' => 'Sync',
			'detail.gameAchievements.syncTooltip' => 'Sync achievements from Steam',
			'detail.gameAchievements.syncSuccess' => 'Steam achievements synced',
			'detail.gameAchievements.syncFailed' => 'Could not sync Steam achievements',
			'detail.gameAchievements.syncNotLoaded' => 'Sync from Steam to load achievements.',
			'detail.gameAchievements.syncEmpty' => 'This game has no achievements on Steam.',
			'detail.gameAchievements.unlockedTooltip' => 'Unlocked (click to lock)',
			'detail.gameAchievements.lockedTooltip' => 'Locked (click to unlock)',
			'detail.gameAchievements.pageSummary' => ({required int page, required int totalPages, required int visible, required int total}) => 'Page ${page} of ${totalPages} (showing ${visible} of ${total} achievements)',
			'detail.gameAchievements.previousPage' => 'Prev',
			'detail.gameAchievements.nextPage' => 'Next',
			'detail.largeViewTooltip' => 'Large view',
			'detail.linkedSourcesAdd' => 'Add',
			'detail.linkedSourcesAdded' => 'Source linked',
			'detail.linkedSourcesEmpty' => 'Bind MangaLib, AniList or another source to keep all records of the title in one place.',
			'detail.linkedSourcesFieldsCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} field', other: '${count} fields', zero: '0 fields', ), 
			'detail.linkedSourcesIdLabel' => 'ID or link',
			'detail.linkedSourcesKinopoisk' => 'Kinopoisk',
			'detail.linkedSourcesLink' => 'Link',
			'detail.linkedSourcesLoadError' => 'Failed to load sources',
			'detail.linkedSourcesMakePrimary' => 'Make primary',
			'detail.linkedSourcesOpen' => 'Open on site',
			'detail.linkedSourcesPrimarySource' => 'Primary source',
			'detail.linkedSourcesRelink' => 'Change',
			'detail.linkedSourcesRemove' => 'Remove',
			'detail.linkedSourcesSourceLabel' => 'Source',
			'detail.linkedSourcesTakenLabel' => 'Data taken:',
			'detail.linkedSourcesTitle' => 'External sources',
			'detail.linkedSourcesUpdated' => 'Sources updated',
			'detail.bookFormats.light_novel' => 'Light Novel',
			'detail.bookFormats.web_novel' => 'Web Novel',
			'detail.bookFormats.graphic_novel' => 'Graphic Novel',
			'detail.bookFormats.comics' => 'Comics',
			'detail.bookFormats.ebook' => 'E-book',
			'detail.bookFormats.audiobook' => 'Audiobook',
			'detail.bookFormats.hardcover' => 'Hardcover',
			'detail.bookFormats.paperback' => 'Paperback',
			'detail.mangaFormats.light_novel' => 'Light Novel',
			'detail.mangaFormats.manga' => 'Manga',
			'detail.mangaFormats.manhua' => 'Manhua',
			'detail.mangaFormats.manhwa' => 'Manhwa',
			'detail.mangaFormats.novel' => 'Novel',
			'detail.mangaFormats.oel' => 'Oel manga',
			'detail.mangaFormats.web_novel' => 'Web Novel',
			'detail.markFavorite' => 'Add to favorites',
			'detail.markRead' => 'Mark as read',
			'detail.markSeasonWatched' => 'Mark season watched',
			'detail.markVolumeComplete' => 'Mark volume completed',
			'detail.markWatched' => 'Mark as watched',
			'detail.metadataMergeKept' => 'Empty fields updated, your edits kept.',
			'detail.metadataUpdated' => 'Metadata updated successfully.',
			'detail.minPerEp' => 'min / ep',
			'detail.minShort' => 'min',
			'detail.minutesPerEpisodeValue' => ({required num minutes}) => '${minutes} min / ep',
			'detail.noRecommendations' => 'No recommendations found.',
			'detail.noSynopsis' => 'No description available.',
			'detail.notFound' => 'Title not found.',
			'detail.notesHint' => 'Personal thoughts, impressions and review draft.',
			'detail.notesPlaceholder' => 'You don\'t have personal notes for this title yet. Click to save your impressions or a draft review...',
			'detail.notesSaved' => 'Notes saved.',
			'detail.notesShort' => 'Notes',
			'detail.restoreNotes' => 'Expand notes',
			'detail.restoreQuotes' => 'Expand quotes',
			'detail.resizeQuotesNotes' => 'Resize quotes and notes',
			'detail.originalLanguage' => 'Language',
			'detail.originalTitle' => 'Original title',
			'detail.overviewBadge' => 'Overview',
			'detail.overwriteCancel' => 'Cancel',
			'detail.overwriteFull' => 'Overwrite everything from the source',
			'detail.overwriteHint' => 'What should happen to the fields you edited by hand?',
			'detail.overwriteSafe' => 'Update only empty (keep my edits)',
			'detail.overwriteTitle' => 'Your manual edits were detected',
			'detail.pagesLabel' => 'Pages',
			'detail.platformNotSelected' => 'Not selected',
			'detail.playLocationLabel' => 'Played on',
			'detail.playLocationPlaceholder' => 'Choose or type',
			'detail.playLocationPiratedCopy' => 'Pirated copy',
			'detail.previewModal.addToLibrary' => 'Add to library',
			'detail.previewModal.addingToLibrary' => 'Adding…',
			'detail.previewModal.author' => 'Author',
			'detail.previewModal.chaptersCount' => ({required num count}) => 'Chapters: ${count}',
			'detail.previewModal.close' => 'Close',
			'detail.previewModal.count' => 'Count',
			'detail.previewModal.description' => 'Description',
			'detail.previewModal.episodesCount' => ({required num count}) => 'Episodes: ${count}',
			'detail.previewModal.episodesList' => ({required num count}) => 'Episode list (${count})',
			'detail.previewModal.initialStatus' => 'Initial status',
			'detail.previewModal.initialStatusLabel' => 'Initial status:',
			'detail.previewModal.noData' => 'No data',
			'detail.previewModal.noDescription' => 'No description available',
			'detail.previewModal.noRatings' => 'Rating: No data',
			'detail.previewModal.platform' => 'Platform',
			'detail.previewModal.studio' => 'Studio / Network',
			'detail.previewModal.year' => 'Year',
			'detail.progressShort' => 'Progress',
			'detail.progressTitle' => 'Your progress',
			'detail.progressUnsupported' => 'Progress is not tracked for this type.',
			'detail.providerLabel' => 'Provider',
			'detail.quickFacts' => 'Quick facts',
			'detail.quotesAdd' => 'Add quote',
			'detail.quotesCancel' => 'Cancel',
			'detail.quotesContextPlaceholder' => 'Page or chapter (e.g. p. 84)',
			'detail.quotesDelete' => 'Delete',
			'detail.quotesDeleteConfirmBtn' => 'Delete',
			'detail.quotesEmpty' => 'You have no saved quotes yet. Click + to save your favorite excerpt.',
			'detail.quotesPlaceholder' => 'Enter a quote or memorable excerpt...',
			'detail.quotesSave' => 'Save quote',
			'detail.quotesShort' => 'Quotes',
			'detail.quotesTitle' => 'Quotes & highlights',
			'detail.rateButton' => 'Rate',
			'detail.ratingValue' => ({required num score}) => '${score} / 10',
			'detail.readMore' => 'Read more',
			'detail.readingFormatLabel' => 'Reading format',
			'detail.readingFormatPresets.0' => 'E-book',
			'detail.readingFormatPresets.1' => 'Print',
			'detail.readingFormatPresets.2' => 'Audiobook',
			'detail.relatedEmpty' => 'This title does not belong to a franchise.',
			'detail.relatedMissingTitle' => 'Title',
			'detail.relatedUnknownTitle' => 'Unknown',
			'detail.relatedPreview.close' => 'Close',
			'detail.relatedSubtitle' => 'Related franchise entries, sequels, spin-offs and adaptations',
			'detail.relatedTitle' => 'Related titles',
			'detail.relations.adaptation' => 'Adaptation',
			'detail.relations.alternative' => 'Alternative',
			'detail.relations.character' => 'Special',
			'detail.relations.other' => 'Related',
			'detail.relations.prequel' => 'Prequel',
			'detail.relations.sequel' => 'Sequel',
			'detail.relations.sideStory' => 'Side Story',
			'detail.relations.spinOff' => 'Spin-off',
			'detail.relations.summary' => 'Recap',
			'detail.releaseDateLabel' => 'Release date',
			'detail.releaseStatuses.cancelled' => 'Cancelled',
			'detail.releaseStatuses.finished' => 'Finished',
			'detail.releaseStatuses.hiatus' => 'On Hiatus',
			'detail.releaseStatuses.notYetReleased' => 'Not Yet Released',
			'detail.releaseStatuses.releasing' => 'Releasing',
			'detail.resetSeason' => 'Reset season',
			'detail.roleMain' => 'Main',
			'detail.roleSupporting' => 'Supporting',
			'detail.romajiTitle' => 'Romaji title',
			'detail.saveCriteriaOnly' => 'Criteria only',
			'detail.saveDetailedScore' => ({required num score}) => 'Save (${score} ★)',
			'detail.saveNotes' => 'Save notes',
			'detail.showOriginal' => 'Original',
			'detail.showSupporting' => 'Show supporting',
			'detail.sortAsc' => 'From start',
			'detail.sortDesc' => 'From end',
			'detail.source' => 'Data source',
			'detail.starAria' => ({required num score}) => 'Rate ${score}',
			'detail.startDateLabel' => 'Start date',
			'detail.startedLabel' => 'Started',
			'detail.statusAnnounced' => 'Announced',
			'detail.statusFinished' => 'Finished',
			'detail.statusOngoing' => 'Ongoing',
			'detail.statusWithValue' => ({required String status}) => 'Status: ${status}',
			'detail.synopsisTitle' => 'Synopsis',
			'detail.tabEpisodes' => 'Episodes',
			'detail.tabGallery' => 'Gallery',
			'detail.tabOverview' => 'Overview',
			'detail.tabRecommendations' => 'Recommendations',
			'detail.tabRelatedMedia' => 'Related',
			'detail.tabVolumes' => 'Volumes',
			'detail.tagsLabel' => 'Tags',
			'detail.trailerNotFound' => 'Trailer not found',
			'detail.trailerAgeRestriction' => 'This video has an age restriction',
			'detail.trailerPlaybackFailed' => 'Could not load the trailer',
			'detail.trailerOpenBrowser' => 'Open in browser',
			'detail.trailerTitle' => 'Trailer',
			'detail.translate' => 'Translate',
			'detail.translating' => 'Translating…',
			'detail.unmarkFavorite' => 'Remove from favorites',
			'detail.unmarkRead' => 'Unmark',
			'detail.unwatchAction' => 'Unmark watched',
			'detail.updateMetadata' => 'Update metadata',
			'detail.updatingMetadata' => 'Updating…',
			'detail.userScoreLabel' => 'Your score',
			'detail.viewGrid' => 'Grid',
			'detail.viewGrouped' => 'Grouped',
			'detail.viewTimeline' => 'Timeline',
			'detail.voiceActorsTitle' => 'Voice Cast',
			'detail.voiceStudioLabel' => 'Voice studio',
			'detail.voiceStudioPresetsAnime.0' => 'AniLibria',
			'detail.voiceStudioPresetsAnime.1' => 'Studio Band',
			'detail.voiceStudioPresetsAnime.2' => 'AniDUB',
			'detail.voiceStudioPresetsAnime.3' => 'Original',
			'detail.voiceStudioPresetsAnime.4' => 'Subtitles',
			'detail.voiceStudioPresetsAnime.5' => 'HDRezka',
			'detail.voiceStudioPresetsOther.0' => 'Netflix',
			'detail.voiceStudioPresetsOther.1' => 'Kinopoisk',
			'detail.voiceStudioPresetsOther.2' => 'HDRezka',
			'detail.voiceStudioPresetsOther.3' => 'LostFilm',
			'detail.voiceStudioPresetsOther.4' => 'Original',
			'detail.voiceStudioPresetsOther.5' => 'Subtitles',
			'detail.voiceStudioPresetsOther.6' => 'Amazon Prime Video',
			'detail.volumeLabel' => 'Current volume',
			'detail.volumeProgress' => 'Volume progress',
			'detail.volumesLabel' => 'Volumes',
			'detail.volumesWithCount' => ({required num count}) => 'Volumes: ${count}',
			'detail.votes' => ({required num count}) => 'Votes: ${count}',
			'detail.watchAction' => 'Mark as watched',
			'detail.watchedOnLabel' => 'Watched on',
			'detail.watchedOnPlaceholder' => 'Pick or type',
			'detail.yourNotes' => 'Your notes and thoughts',
			'detail.yourRating' => 'Your personal score',
			'detail.yourRatingWithScore' => ({required num score}) => 'Your personal score: ${score}',
			'detailFlow.galleryActions' => 'Screenshot actions',
			'detailFlow.metadataQueued' => 'Metadata refresh queued',
			'detailFlow.reloadFailed' => 'Could not reload the updated details',
			'detailModal.author' => 'Author',
			'detailModal.dateEmpty' => '—',
			'detailModal.delete' => 'Delete',
			'detailModal.director' => 'Director',
			'detailModal.edit' => 'Edit',
			'detailModal.finishedAt' => 'Finished at',
			'detailModal.network' => 'Network',
			'detailModal.platform' => 'Platform',
			'detailModal.scoreEmpty' => 'Not rated',
			'detailModal.startedAt' => 'Started at',
			'detailModal.studio' => 'Studio',
			'detailModal.typeLabel' => 'Type',
			'detailModal.valueEmpty' => '—',
			'detailedScore.gameplay' => 'Gameplay',
			'detailedScore.storyAndLore' => 'Story & Lore',
			'detailedScore.visualsAndArt' => 'Visuals & Art',
			'detailedScore.musicAndSound' => 'Sound & OST',
			'detailedScore.enjoyment' => 'Enjoyment',
			'detailedScore.story' => 'Story',
			'detailedScore.characters' => 'Characters',
			'detailedScore.writingStyle' => 'Writing Style',
			'detailedScore.pacing' => 'Pacing',
			'detailedScore.impact' => 'Impact',
			'detailedScore.art' => 'Art',
			'detailedScore.atmosphere' => 'Enjoyment',
			'detailedScore.visuals' => 'Visuals',
			'detailedScore.soundAndSoundtrack' => 'Sound & OST',
			'detailedScore.clearCriterion' => ({required String criterion}) => 'Clear ${criterion}',
			'dropReason.badgePrefix' => 'Reason: ',
			'dropReason.changeReason' => 'Change reason',
			'dropReason.deleteReason' => 'Remove reason',
			'dropReason.modalTitle' => 'Why did you drop this?',
			'dropReason.notesPlaceholder' => 'Short note (optional)...',
			'dropReason.reasonLabel' => 'Reason',
			'dropReason.reasons.abandoned' => 'Abandoned / On hiatus',
			'dropReason.reasons.annoying_characters' => 'Annoying characters / Cliches',
			'dropReason.reasons.art_downgrade' => 'Art downgrade',
			'dropReason.reasons.bad_perf' => 'Bugs / Poor optimization',
			'dropReason.reasons.bad_plot' => 'Disappointing plot / Ruined ending',
			'dropReason.reasons.bad_translation' => 'Terrible / Machine translation',
			'dropReason.reasons.boring' => 'Boring / Dragged out',
			'dropReason.reasons.fillers' => 'Fillers / Padding',
			'dropReason.reasons.grind' => 'Tiresome grind / Repetitive',
			'dropReason.reasons.lost_interest' => 'Lost interest / Grew cold',
			'dropReason.reasons.no_time' => 'No time / Burnout',
			'dropReason.reasons.other' => 'Other reason',
			'dropReason.reasons.too_hard' => 'Too hard / Unbeatable',
			'dropReason.reasons.unspecified' => 'Not specified',
			'dropReason.save' => 'Save',
			'dropReason.skip' => 'Skip',
			'editWorkspace.resetLayout' => 'Reset layout',
			'editorFlow.tags' => 'Tags',
			'editorFlow.tagsHint' => 'Separate tags with commas or line breaks.',
			'editorFlow.tagsLines' => 'Enter one tag per line. Commas are part of these tags.',
			'episodes.cancelReset' => 'Cancel',
			'episodes.confirmReset' => 'Really reset?',
			'episodes.filterAll' => 'All',
			'episodes.filterUnwatched' => 'Unwatched',
			'episodes.filterWatched' => 'Watched',
			'episodes.markAll' => 'All',
			'episodes.markSeason' => 'Mark season',
			'episodes.markUpTo' => 'watch up to this',
			'episodes.nextBadge' => 'Next',
			'episodes.noEpisodes' => 'Episode list unavailable',
			'episodes.paceLabelColon' => 'Pace:',
			'episodes.perDay' => 'ep./day',
			'episodes.resetAll' => 'Reset all',
			'episodes.seriesHeading' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: 'Series · ${n} season', other: 'Series · ${n} seasons', ), 
			'episodes.sortNewFirst' => 'Newest first',
			'episodes.sortOldFirst' => 'Oldest first',
			'episodes.sortTitle' => 'Episode sort order',
			'episodes.titlePrefixPattern' => '^(?:Episode|Ep\\.?|Серия|Эпизод)\\s*\\d+\\s*[-–—:.]\\s*',
			'episodes.totalEpProgress' => ({required int total}) => '  / ${total} ep.',
			'episodes.unmarkSeason' => 'Clear season',
			'errors.connectionError' => 'Could not connect to the local Tsundoku server.',
			'errors.connectionTimeout' => 'Connection to the server timed out.',
			'errors.forbidden' => 'Insufficient token permissions',
			'errors.receiveTimeout' => 'The server took too long to respond. Try again or select fewer sites.',
			'errors.requestCancelled' => 'The request was cancelled.',
			'errors.requestFailed' => 'The request could not be completed.',
			'errors.coverBlurUnavailable' => 'Update the connected Tsundoku server to use cover blur.',
			'errors.unexpected' => 'Something went wrong. Please try again.',
			'errors.invalidJsonc' => 'The file is not valid JSON or JSONC.',
			'franchise.editGrouping' => 'Edit grouping',
			'franchise.ungroup' => 'Ungroup all',
			'franchise.ungroupConfirm' => 'Ungroup all titles?',
			'franchise.ungroupHint' => 'The titles will return to the library with their progress, ratings, notes, and files.',
			'franchise.loadingFailed' => 'Could not load the franchise',
			'franchise.markPrimaryCover' => 'Use as group cover',
			'franchise.primaryCover' => 'Primary',
			'franchise.expandAll' => 'Expand all',
			'franchise.collapseAll' => 'Collapse all',
			'franchise.allParts' => 'All',
			'franchise.characteristics' => 'Characteristics',
			'franchise.partCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} part', other: '${count} parts', ), 
			'franchise.progressTitle' => 'Group progress',
			'franchise.progressUnits' => 'Units tracked',
			'franchise.titles' => 'Titles',
			'franchise.hours' => 'Hours',
			'franchise.membersCompleted' => ({required int current, required int total}) => '${current} of ${total} titles completed',
			'franchise.timeSpent' => 'Time spent',
			'franchise.decreaseProgress' => ({required String title}) => 'Decrease progress for ${title}',
			'franchise.increaseProgress' => ({required String title}) => 'Increase progress for ${title}',
			'franchise.startedAt' => 'Started',
			'franchise.completedAt' => 'Completed',
			'franchise.releaseStatus' => 'Release status',
			'franchise.authors' => 'Authors',
			'franchise.staff' => 'Staff',
			'franchise.cast' => 'Cast',
			'franchise.people' => 'Authors and staff',
			'franchise.ratings' => 'Ratings',
			'franchise.averageRatings' => 'Group averages',
			'franchise.memberRatings' => 'Ratings by title',
			'franchise.userAverage' => 'Average personal rating',
			'franchise.userOverride' => 'Personal rating override',
			'franchise.addNote' => 'Add note',
			'franchise.editNote' => 'Edit note',
			'franchise.deleteNote' => 'Delete this member’s note?',
			'franchise.editQuote' => 'Edit quote',
			'franchise.deleteQuote' => 'Delete this member’s quote?',
			'franchise.chooseMember' => 'Choose a title',
			'franchise.addRecommendation' => 'Add to franchise',
			'franchise.blacklistRecommendation' => 'Stop suggesting this title',
			'franchise.noGallery' => 'No member images yet',
			'franchise.noFiles' => 'No member files yet',
			'franchiseDialog.manualTitle' => 'Group library items',
			'franchiseDialog.editTitle' => 'Edit grouping',
			'franchiseDialog.newGroup' => 'New group',
			'franchiseDialog.existingGroup' => 'Existing group',
			'franchiseDialog.groupTitle' => 'Group title',
			'franchiseDialog.searchItems' => 'Search library titles',
			'franchiseDialog.searchGroups' => 'Search groups',
			'franchiseDialog.recommendedMatches' => 'Recommended matches',
			'franchiseDialog.allTitles' => 'All titles',
			'franchiseDialog.noItems' => 'No matching ungrouped titles.',
			'franchiseDialog.noGroups' => 'No matching groups.',
			'franchiseDialog.createGroup' => 'Create group',
			'franchiseDialog.createGroupWithCount' => ({required int count}) => 'Create group (${count})',
			'franchiseDialog.addToGroup' => 'Add to group',
			'franchiseDialog.addMembers' => 'Add members',
			'franchiseDialog.removeMember' => 'Remove from group',
			'franchiseDialog.reorderMember' => 'Drag to reorder',
			'franchiseDialog.fewMembers' => 'Fewer than two titles would remain. Ungroup to return all titles to the library.',
			'franchiseDialog.ungroup' => 'Ungroup',
			'franchiseNavigation.groupTitle' => 'Franchise group',
			'franchiseNavigation.memberCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} member', other: '${count} members', ), 
			'franchiseNavigation.inGroup' => ({required Object title}) => 'In the “${title}” group',
			'franchiseNavigation.partOfGroup' => ({required Object title}) => 'Part of the “${title}” group',
			'franchiseNavigation.manualGrouping' => 'Group titles…',
			'franchiseNavigation.libraryResults' => 'Library',
			'franchiseNavigation.activityDate' => 'Last activity',
			'genres.genres.action' => 'Action',
			'genres.genres.adventure' => 'Adventure',
			'genres.genres.animals' => 'Animals',
			'genres.genres.animation' => 'Animation',
			'genres.genres.anime' => 'Anime',
			'genres.genres.arcade' => 'Arcade',
			'genres.genres.art_and_design' => 'Art & Design',
			'genres.genres.biography' => 'Biography',
			'genres.genres.board_and_card' => 'Board & Card',
			'genres.genres.book' => 'Book',
			'genres.genres.boys_love' => 'Boys\' Love',
			'genres.genres.business_economics' => 'Business & Economics',
			'genres.genres.casual' => 'Casual',
			'genres.genres.classic' => 'Classic',
			'genres.genres.comedy' => 'Comedy',
			'genres.genres.comics' => 'Comics',
			'genres.genres.crime' => 'Crime',
			'genres.genres.cyberpunk' => 'Cyberpunk',
			'genres.genres.dark_fantasy' => 'Dark Fantasy',
			'genres.genres.demons' => 'Demons',
			'genres.genres.detective' => 'Detective',
			'genres.genres.documentary' => 'Documentary',
			'genres.genres.donghua' => 'Donghua',
			'genres.genres.doujinshi' => 'Doujinshi',
			'genres.genres.drama' => 'Drama',
			'genres.genres.early_access' => 'Early Access',
			'genres.genres.ecchi' => 'Ecchi',
			'genres.genres.education' => 'Education',
			'genres.genres.erotica' => 'Erotica',
			'genres.genres.fairy_tale' => 'Fairy Tale',
			'genres.genres.family' => 'Family',
			'genres.genres.fantasy' => 'Fantasy',
			'genres.genres.fighting' => 'Fighting',
			'genres.genres.film_noir' => 'Film Noir',
			'genres.genres.folklore' => 'Folklore',
			'genres.genres.free_to_play' => 'Free to Play',
			'genres.genres.game_show' => 'Game Show',
			'genres.genres.gender_bender' => 'Gender Bender',
			'genres.genres.girls_love' => 'Girls\' Love',
			'genres.genres.gore' => 'Gore',
			'genres.genres.gourmet' => 'Gourmet',
			'genres.genres.graphic_novel' => 'Graphic Novel',
			'genres.genres.gun_fu' => 'Gun Fu',
			'genres.genres.harem' => 'Harem',
			'genres.genres.hentai' => 'Hentai',
			'genres.genres.historical' => 'Historical',
			'genres.genres.horror' => 'Horror',
			'genres.genres.indie' => 'Indie',
			'genres.genres.isekai' => 'Isekai',
			'genres.genres.josei' => 'Josei',
			'genres.genres.kids' => 'Kids',
			'genres.genres.light_novel' => 'Light Novel',
			'genres.genres.mahou_shoujo' => 'Mahou Shoujo',
			'genres.genres.manga' => 'Manga',
			'genres.genres.manhua' => 'Manhua',
			'genres.genres.manhwa' => 'Manhwa',
			'genres.genres.martial_arts' => 'Martial Arts',
			'genres.genres.mecha' => 'Mecha',
			'genres.genres.medical' => 'Medical',
			'genres.genres.military' => 'Military',
			'genres.genres.mmo' => 'MMO',
			'genres.genres.music' => 'Music',
			'genres.genres.mystery' => 'Mystery',
			'genres.genres.news' => 'News',
			'genres.genres.one_shot' => 'One-shot',
			'genres.genres.parody' => 'Parody',
			'genres.genres.philosophical' => 'Philosophical',
			'genres.genres.platformer' => 'Platformer',
			'genres.genres.poetry' => 'Poetry',
			'genres.genres.political' => 'Political',
			'genres.genres.post_apocalypse' => 'Post-Apocalyptic',
			'genres.genres.programming_it' => 'Programming & IT',
			'genres.genres.psychological' => 'Psychological',
			'genres.genres.puzzle' => 'Puzzle',
			'genres.genres.racing' => 'Racing',
			'genres.genres.reality_tv' => 'Reality TV',
			'genres.genres.religion' => 'Religion',
			'genres.genres.roguelike' => 'Roguelike',
			'genres.genres.romance' => 'Romance',
			'genres.genres.rpg' => 'RPG',
			'genres.genres.sandbox' => 'Sandbox',
			'genres.genres.school' => 'School',
			'genres.genres.sci_fi' => 'Sci-Fi',
			'genres.genres.science' => 'Science',
			_ => null,
		} ?? switch (path) {
			'genres.genres.seinen' => 'Seinen',
			'genres.genres.self_help' => 'Self-Help',
			'genres.genres.shooter' => 'Shooter',
			'genres.genres.short' => 'Short',
			'genres.genres.shoujo' => 'Shoujo',
			'genres.genres.shounen' => 'Shounen',
			'genres.genres.simulation' => 'Simulation',
			'genres.genres.slice_of_life' => 'Slice of Life',
			'genres.genres.space' => 'Space',
			'genres.genres.space_opera' => 'Space Opera',
			'genres.genres.sports' => 'Sports',
			'genres.genres.steampunk' => 'Steampunk',
			'genres.genres.strategy' => 'Strategy',
			'genres.genres.superhero' => 'Superhero',
			'genres.genres.supernatural' => 'Supernatural',
			'genres.genres.survival' => 'Survival',
			'genres.genres.talk_show' => 'Talk Show',
			'genres.genres.thriller' => 'Thriller',
			'genres.genres.time_travel' => 'Time Travel',
			'genres.genres.tv_movie' => 'TV Movie',
			'genres.genres.urban_fantasy' => 'Urban Fantasy',
			'genres.genres.utilities_software' => 'Utilities & Software',
			'genres.genres.vampire' => 'Vampire',
			'genres.genres.visual_novel' => 'Visual Novel',
			'genres.genres.war' => 'War',
			'genres.genres.web_comic' => 'Web Comic',
			'genres.genres.webtoon' => 'Webtoon',
			'genres.genres.western' => 'Western',
			'genres.genres.work_life' => 'Work Life',
			'genres.genres.zombies' => 'Zombies',
			'goalCycles.metric' => 'What counts toward this goal',
			'goalCycles.current' => 'Currently completed titles',
			'goalCycles.unique' => 'Distinct titles finished in the goal year',
			'goalCycles.all' => 'All completions, including repeats',
			'goalCycles.dated' => 'Only recorded completion dates in the goal year count. Release years are optional.',
			'goalCycles.unsupported' => 'Update the server to use repeat-aware goals.',
			'goalCycles.previewFailed' => 'Could not preview this goal. No changes were saved.',
			'goalCycles.credit' => ({required num year, required num count}) => 'Progress for ${year} would start at ${count}. Create this goal?',
			'goalCycles.compare' => ({required num previous, required num year, required num count}) => 'Current progress is ${previous}. With these rules, progress for ${year} would be ${count}. Save the changes?',
			'goals.completedBadge' => 'Completed',
			'goals.confirmDeleteBtn' => 'Delete',
			'goals.createGoal' => 'New goal',
			'goals.deleteConfirm' => ({required String title}) => 'Delete goal "${title}"?',
			'goals.deleteGoal' => 'Delete goal',
			'goals.deleted' => 'Goal deleted',
			'goals.empty' => 'No goals for this year yet — create the first one!',
			'goals.finishHint' => 'Finish titles — progress updates automatically',
			'goals.loadFailed' => 'Failed to load goals',
			'goals.modal.categoryAll' => 'Everything',
			'goals.modal.categoryField' => 'Category',
			'goals.modal.create' => 'Create goal',
			'goals.modal.createFailed' => 'Failed to create the goal',
			'goals.modal.createTitle' => 'New goal',
			'goals.modal.customTab' => 'Custom goal',
			'goals.modal.descriptionField' => 'Description (optional)',
			'goals.modal.iconField' => 'Icon',
			'goals.modal.targetField' => 'Target count',
			'goals.modal.templateAnime' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: 'Watch ${n} anime', other: 'Watch ${n} anime', ), 
			'goals.modal.templateBooks' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: 'Read ${n} book', other: 'Read ${n} books', ), 
			'goals.modal.templateGames' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: 'Finish ${n} game', other: 'Finish ${n} games', ), 
			'goals.modal.templateRetro' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: 'Retro marathon: ${n} pre-2000 movie', other: 'Retro marathon: ${n} pre-2000 movies', ), 
			'goals.modal.templatesTab' => 'Quick templates',
			'goals.modal.titleField' => 'Title',
			'goals.modal.yearField' => 'Year',
			'goals.noMatches' => 'No titles count toward this goal yet',
			'goals.overallProgress' => 'Overall progress',
			'goals.stepsSummary' => ({required num current, required num target, required num percent}) => 'Total steps: ${current} of ${target} (${percent}%)',
			'goals.summaryOf' => ({required num total, required num done}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(total, one: '${done} of ${total} goal completed', other: '${done} of ${total} goals completed', zero: '${done} of ${total} goals completed', ), 
			'goals.yearLabel' => 'Year',
			'goalsFlow.chooseYear' => 'Choose a year',
			'goalsFlow.invalidYear' => 'Enter a year from 1900 to 2200.',
			'goalsFlow.invalidTarget' => 'Enter a target from 1 to 100,000.',
			'goalsFlow.edit' => 'Edit goal',
			'goalsFlow.failed' => 'Could not save your changes.',
			'goalsFlow.unsupported' => 'This server does not support editing goals. Update the server and try again.',
			'goalsFlow.missing' => 'Goal not found. Refresh the goals list.',
			'goalsFlow.from' => 'Release year from',
			'goalsFlow.to' => 'Release year to',
			'goalsFlow.conditions' => 'The goal year counts titles completed that year. Release years are optional.',
			'goalsFlow.extra' => 'Other filters will be preserved.',
			'goalsFlow.range' => 'Enter release years between 1 and 9999, earliest first.',
			'gridFlow.emptyLibrary' => 'Your library is empty',
			'gridFlow.findTitle' => 'Search for a title',
			'gridFlow.importTitles' => 'Import titles',
			'gridFlow.clearFilters' => 'Clear filters',
			'gridFlow.chapterPaceUnknown' => 'Time per chapter unknown',
			'gridFlow.unknownCount' => ({required int count}) => 'Titles without a chapter time estimate — ${count}',
			'grouping.all' => 'All',
			'grouping.byFranchise' => 'By franchise',
			'grouping.byStatus' => 'By status',
			'grouping.label' => 'Grouping',
			'grouping.noFranchise' => 'No franchise',
			'header.addButton' => 'Add media',
			'header.description' => 'Personal tracker for games, movies, books and TV shows',
			'header.exit' => 'Exit / Power',
			'header.language' => 'Interface language',
			'header.offlineBadgeText' => 'Offline',
			'header.offlineBadgeTooltip' => 'Offline mode active: external networks blocked, search runs only on local databases',
			'header.searchButton' => 'Search titles',
			'header.searchTooltip' => 'Search titles — Ctrl+K',
			'header.updatingData' => 'Updating data...',
			'holdToDelete.deleting' => 'Deleting…',
			'holdToDelete.hint' => 'Hold for 1 sec',
			'home.allCategories' => 'All categories',
			'home.categories' => 'Categories',
			'home.groupByStatus' => 'By status',
			'home.groupByType' => 'By media type',
			'home.groupNone' => 'No grouping',
			'home.grouping' => 'Grouping',
			'home.showAllRows' => 'Show all (currently limited to 6 rows)',
			'home.limitToSixRows' => 'Limit to 6 rows',
			'home.randomEmpty' => 'Nothing to pick from — adjust the filters',
			'home.randomPick' => 'Random title',
			'home.randomPickToast' => ({required String title}) => 'Selected: ${title} 🎲',
			'home.resetFilters' => 'Reset filters',
			'home.searchPlaceholder' => 'Search home...',
			'iconFlow.desktopIconTitle' => 'Desktop window icon',
			'iconFlow.desktopIconDescription' => 'Choose the Tsundoku window icon for Windows and Linux. The Android app icon stays the same.',
			'importModal.addToList' => 'Add imported titles to a list',
			'importModal.anilistFileTab' => 'Upload JSON file',
			'importModal.anilistProfileTab' => 'By profile username',
			'importModal.anilistUsername' => 'AniList username',
			'importModal.anilistUsernameError' => 'Enter an AniList username.',
			'importModal.anilistUsernamePlaceholder' => 'e.g. Mai-kun',
			'importModal.animeLibSub' => 'Anime',
			'importModal.anixartFavoritesCheckbox' => 'Create a custom \'Favorites\' list for starred titles',
			'importModal.anixartUnwatchingStatusLabel' => 'Status for titles marked \'Not watching\' (Favorites only)',
			'importModal.bookmarkletButton' => 'Browser bookmarklet button',
			'importModal.bookmarkletButtonText' => '📥 Tsundoku Import (drag to bookmarks)',
			'importModal.bookmarkletDragAlert' => '📌 Drag this button to your browser bookmarks bar (Ctrl+Shift+B)!\n\nOr click \'Copy bookmarklet link\' on the right to create the bookmark manually.',
			'importModal.bookmarkletDragHint' => '← drag and drop to your bookmarks bar',
			'importModal.bookmarkletDragTooltip' => 'Click and drag to browser bookmarks bar (Ctrl+Shift+B)',
			'importModal.bookmarkletInstruction' => 'Drag this button to your browser bookmarks bar',
			'importModal.bookmarkletInstructionSuffix' => '. Then open any page on MangaLib, AnimeLib, or RanobeLib and just click the bookmark!',
			'importModal.changeFile' => 'Change file',
			'importModal.checkProfile' => 'Check',
			'importModal.chooseListError' => 'Choose a list.',
			'importModal.clipboardEmpty' => 'Clipboard is empty. Copy and run the script on any Lib website first, then click this button.',
			'importModal.clipboardNoJson' => 'Clipboard does not contain valid bookmark JSON. Make sure the collector script completed.',
			'importModal.clipboardUnavailable' => 'Clipboard is unavailable in your browser. Choose \'File\' tab and upload your tsundoku-sociallib.json.',
			'importModal.close' => 'Close',
			'importModal.collectViaScript' => 'Collect bookmarks via browser script (100% Cloudflare bypass)',
			'importModal.completed' => 'Completed',
			'importModal.continueImport' => 'Continue import',
			'importModal.copyBookmarkletFailed' => 'Failed to copy bookmarklet to clipboard',
			'importModal.copyBookmarkletLink' => 'Copy bookmarklet link',
			'importModal.copyCollectorScript' => 'Copy collector script',
			'importModal.copyScriptFailed' => 'Failed to copy script to clipboard',
			'importModal.copyTemplate' => 'Copy JSON example',
			'importModal.customFolderCountLabel' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} title', other: '${count} titles', zero: '0 titles', ), 
			'importModal.customFolderDefaultName' => 'Custom folder',
			'importModal.customFolders' => 'Custom folders',
			'importModal.customFoldersCreateListFor' => ({required String folder}) => 'Create «${folder}» list in Tsundoku and add these titles there',
			'importModal.customFoldersCreateLists' => 'Create matching lists in Tsundoku and add these titles there',
			'importModal.customFoldersExplanation' => 'Found titles from custom SocialLib folders. Choose status and list options for each folder:',
			'importModal.customFoldersStatusLabel' => 'Library status',
			'importModal.customFoldersTitle' => 'Custom Lists Setup',
			'importModal.customTitle' => 'Custom file',
			'importModal.defaultList' => ({required String provider}) => '${provider} import',
			'importModal.description' => 'Transfer progress, ratings and lists from popular services or custom files.',
			'importModal.downloadBookmarksDump' => '💾 Download bookmarks copy (.json)',
			'importModal.dropFile' => 'Drop a file here or click to browse',
			'importModal.dropped' => 'Dropped',
			'importModal.droppedRemoved' => 'Dropped / Removed',
			'importModal.duplicatesWithTitles' => ({required String titles}) => 'Duplicates: ${titles}',
			'importModal.existingList' => 'Use an existing list',
			'importModal.failed' => 'The import failed.',
			'importModal.favorites' => 'Favorites',
			'importModal.fileJsonCsv' => 'File .json / .csv',
			'importModal.fileLabel' => 'File or profile',
			'importModal.fileSelected' => 'File selected',
			'importModal.formats' => ({required String formats}) => 'Supported formats: ${formats}',
			'importModal.helpAnilist' => 'Enter your AniList profile username — lists will be loaded via the public API.',
			'importModal.helpAnixart' => 'Export bookmarks from the Anixart mobile app as a CSV file and upload it here.',
			'importModal.helpCustom' => 'Import your own JSON or CSV with the columns: title, type, status, score, progress, totalCount, author / studio / director, releaseYear.',
			'importModal.helpGoodreads' => 'Goodreads: My Books → Import and Export → Export Library.',
			'importModal.helpLetterboxd' => 'Letterboxd: Settings → Data → Export your data (diary.csv / watched.csv / ratings.csv).',
			'importModal.helpMal' => 'MyAnimeList: Profile → Anime List / Manga List → Export. XML and JSON are supported.',
			'importModal.helpMangalib' => 'Fast import for the entire SocialLib ecosystem (MangaLib, AnimeLib, RanobeLib, SlashLib, HentaiLib)',
			'importModal.helpShikimori' => 'Shikimori: export your list from your profile as XML or JSON.',
			'importModal.helpSteam' => 'Your profile and games must be public. Get a Steam Web API key here.',
			'importModal.hentaiLibSub' => '18+',
			'importModal.hideTemplate' => 'Hide template example',
			'importModal.import' => 'Import',
			'importModal.importAnother' => 'Import another',
			'importModal.imported' => 'Imported',
			'importModal.importing' => 'Importing…',
			'importModal.importingStatus' => 'Importing...',
			'importModal.instantCollector' => 'Instant bookmark collector',
			'importModal.instantCollectorDesc' => 'Bypasses Cloudflare restrictions, instantly exporting bookmarks from all chosen Lib sites with progress, scores, and statuses.',
			'importModal.instantCollectorTitle' => '1-second bookmarks export directly from your browser',
			'importModal.invalidFile' => 'This file format is not supported for this source.',
			'importModal.linkCopied' => 'Link copied!',
			'importModal.listNameError' => 'Enter a name for the new list.',
			'importModal.listsToImport' => 'Lists to import',
			'importModal.mangaLibSub' => 'Manga',
			'importModal.mangalibAuth.authFailed' => 'Failed to open the MangaLib auth window',
			'importModal.mangalibAuth.browserTimingHint' => 'If you just logged in on the site, wait 10–15 seconds or refresh the tab in Zen Browser so the browser saves the session to disk.',
			'importModal.mangalibAuth.checking' => 'Checking the saved token…',
			'importModal.mangalibAuth.connected' => 'Account connected',
			'importModal.mangalibAuth.connectedAs' => ({required String id}) => 'Profile ${id}',
			'importModal.mangalibAuth.connectedToast' => 'MangaLib connected successfully!',
			'importModal.mangalibAuth.connectedWithId' => ({required String id}) => 'Account connected · ID: ${id}',
			'importModal.mangalibAuth.detectButton' => 'Detect session',
			'importModal.mangalibAuth.detectFailedToast' => 'Failed to scan browser profiles',
			'importModal.mangalibAuth.detectFromBrowser' => 'Detect session from browser',
			'importModal.mangalibAuth.detectHint' => 'We pick up the session from Zen Browser, Firefox or Chromium — the token never leaves this device.',
			'importModal.mangalibAuth.detectNotFound' => 'No session found. Sign in at lib.social and try again',
			'importModal.mangalibAuth.detectTitle' => 'MangaLib (SocialLib) authorization',
			'importModal.mangalibAuth.disconnectedToast' => 'MangaLib account disconnected',
			'importModal.mangalibAuth.enterOtherId' => 'Enter another ID / URL',
			'importModal.mangalibAuth.importNow' => 'Import bookmarks',
			'importModal.mangalibAuth.loginShort' => 'Sign in',
			'importModal.mangalibAuth.logout' => 'Sign out',
			'importModal.mangalibAuth.manualTokenPlaceholder' => 'SocialLib bearer token (eyJ…)',
			'importModal.mangalibAuth.manualTokenSave' => 'Save token',
			'importModal.mangalibAuth.manualTokenTitle' => 'Enter a token manually',
			'importModal.mangalibAuth.oneClickHint' => 'Token already saved — bookmarks are fetched directly from the SocialLib API with no browser or Cloudflare.',
			'importModal.mangalibAuth.openLoginPage' => 'Sign in at lib.social',
			'importModal.mangalibAuth.profileInputLabel' => 'MangaLib user ID or profile URL',
			'importModal.mangalibAuth.profileInputPlaceholder' => 'e.g. 123456 or https://mangalib.me/ru/users/123456',
			'importModal.mangalibAuth.reconnect' => 'Switch account',
			'importModal.mangalibAuth.refreshSession' => 'Refresh session',
			'importModal.mangalibAuth.saveFailed' => 'Failed to save the MangaLib token',
			'importModal.mangalibAuth.sessionActive' => 'SocialLib session active',
			'importModal.mangalibAuth.sessionReadyHint' => 'Token connected. Select sites and folders below and click "Start import".',
			'importModal.mangalibAuth.userIdRequired' => 'Enter a User ID or profile URL for SocialLib.',
			'importModal.newList' => 'Create a new list',
			'importModal.newListName' => 'Name of the new list',
			'importModal.jsonFile' => 'JSON file',
			'importModal.openJobs' => 'Open background jobs',
			'importModal.onHoldWaiting' => 'On Hold / Waiting',
			'importModal.oneClickNoF12' => '1 click without F12',
			'importModal.openList' => 'Open list',
			'importModal.options' => '3. Import options',
			'importModal.optionsTitle' => 'Import options',
			'importModal.pasteAndImport' => 'Paste from clipboard and import',
			'importModal.pasteBookmarks' => 'Paste bookmarks JSON',
			'importModal.pasteBookmarksHint' => 'Paste the contents of your SocialLib bookmarks export',
			'importModal.planned' => 'Plan to read',
			'importModal.profileValid' => 'SteamID64 or profile format looks valid.',
			'importModal.ranobeLibSub' => 'Light Novels / Books',
			'importModal.reading' => 'Reading',
			'importModal.readingWatching' => 'Reading / Watching',
			'importModal.recommended' => 'Recommended',
			'importModal.saveSteamKey' => 'Save key to settings',
			'importModal.scriptCopied' => 'Script copied!',
			'importModal.selectFileError' => 'Choose a file to import.',
			'importModal.selectList' => 'Select a list…',
			'importModal.selectedOf' => ({required num selected, required num total}) => 'Selected: ${selected} of ${total}',
			'importModal.showTemplate' => 'Show template example',
			'importModal.skipDuplicates' => 'Skip titles already in my library',
			'importModal.skipped' => 'Duplicates skipped',
			'importModal.clarificationCard' => 'Need review',
			'importModal.openCard' => 'Open card',
			'importModal.openClarify' => 'Review',
			'importModal.emptyCategoryList' => 'No titles in this category.',
			'importModal.alreadyInLibraryPercent' => ({required String title, required num percent}) => 'already in library as «${title}» (${percent}%)',
			'importModal.alreadyInLibrarySimple' => ({required String title}) => 'already in library as «${title}»',
			'importModal.similarToPercent' => ({required String title, required num percent}) => 'similar to «${title}» (${percent}%)',
			'importModal.badgeImported' => 'Imported',
			'importModal.badgeSkipped' => 'Skipped',
			'importModal.badgeMerged' => 'Merged',
			'importModal.badgeClarification' => 'Needs review',
			'importModal.skippedDuplicatesWithCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '1 duplicate skipped', other: 'Duplicates skipped: ${count}', zero: 'Duplicates skipped: 0', ), 
			'importModal.slashLibSub' => 'Slash',
			'importModal.socialLibLoading' => 'Loading SocialLib bookmarks...',
			'importModal.socialLibSites' => 'SocialLib Ecosystem Sites',
			'importModal.source' => 'Choose a source',
			'importModal.sourceTitle' => 'Source selection',
			'importModal.start' => 'Start import',
			'importModal.statusCompleted' => 'Completed',
			'importModal.statusDropped' => 'Dropped',
			'importModal.statusInProgress' => 'In Progress',
			'importModal.statusOnHold' => 'On Hold',
			'importModal.statusPlanned' => 'Planned',
			'importModal.statusSkip' => 'Skip',
			'importModal.steamAchievementsNeedKey' => 'A Steam Web API key is required to sync achievements',
			'importModal.steamApiKey' => 'Steam Web API key (optional if configured on the server)',
			'importModal.steamApiKeyLinkLabel' => 'Get Steam API key: steamcommunity.com/dev/apikey',
			'importModal.steamFileTab' => 'JSON file',
			'importModal.steamKeyConfigured' => '✓ API key is configured on the server',
			'importModal.steamProfile' => 'SteamID64 or public profile URL',
			'importModal.steamProfilePlaceholder' => 'https://steamcommunity.com/id/... or 76561198...',
			'importModal.linkedAccountId' => ({required String id}) => 'ID: ${id}',
			'importModal.steamProfileTab' => 'Public profile',
			'importModal.steamRequired' => 'Enter a SteamID64 or profile URL.',
			'importModal.steamSkipShortSessions' => 'Skip games with less than 2 hours played',
			'importModal.steamSyncAchievements' => 'Pull unlocked achievements from the Steam profile',
			'importModal.step1Text' => 'Open your profile or bookmarks page on any Lib website',
			'importModal.step2TextMid' => ', paste the script, and press',
			'importModal.step2TextPost' => '). The bookmarklet will instantly dump bookmarks.',
			'importModal.step2TextPre' => 'Click the bookmark in your browser (or open dev console with',
			'importModal.step3TextBtn' => '"Paste from clipboard and import"',
			'importModal.step3TextPost' => 'below.',
			'importModal.step3TextPre' => 'If direct upload was blocked by the browser, the data is already copied to clipboard: simply click',
			'importModal.subtitleAnilist' => 'User profile',
			'importModal.subtitleAnixart' => 'Anime CSV export',
			'importModal.subtitleCustom' => 'Universal JSON / CSV',
			'importModal.subtitleMangalib' => 'MangaLib / AnimeLib / RanobeLib',
			'importModal.subtitleSteam' => 'Games / Profile',
			'importModal.success' => 'Import complete',
			'importModal.supportsMangaLibFiles' => 'Supports tsundoku-sociallib.json files',
			'importModal.templateCopied' => 'Example copied',
			'importModal.templateCopyFailed' => 'Failed to copy the example.',
			'importModal.templateCsvLabel' => 'CSV headers',
			'importModal.templateJsonLabel' => 'JSON example',
			'importModal.title' => 'Import your library',
			'importModal.total' => 'Total found',
			'importModal.preview.title' => 'Import Preview',
			'importModal.preview.subtitle' => 'Review parsed items and choose which titles to add to your library',
			'importModal.preview.foundLabel' => ({required num count}) => 'Found: ${count}',
			'importModal.preview.selectedLabel' => ({required num count}) => 'Selected to import: ${count}',
			'importModal.preview.existingLabel' => ({required num count}) => 'Already in library: ${count}',
			'importModal.preview.allChip' => ({required num count}) => 'All (${count})',
			'importModal.preview.allSitesChip' => 'All sites',
			'importModal.preview.searchPlaceholder' => 'Search by title, original title, or author…',
			'importModal.preview.selectAllVisible' => 'Select all visible',
			'importModal.preview.deselectAllVisible' => 'Deselect all visible',
			'importModal.preview.uncheckExisting' => 'Uncheck existing library items',
			'importModal.preview.alreadyInLibrary' => 'Already in library',
			'importModal.preview.alreadyInLibraryNamed' => ({required String title}) => 'Already in library: «${title}»',
			'importModal.preview.newFilterChip' => ({required num count}) => 'New (${count})',
			'importModal.preview.existingFilterChip' => ({required num count}) => 'Already in library (${count})',
			'importModal.preview.clarifyFilterChip' => ({required num count}) => 'Need review (${count})',
			'importModal.preview.probableDuplicateBadge' => 'Possible duplicate',
			'importModal.preview.importSideLabel' => 'Import:',
			'importModal.preview.librarySideLabel' => 'In library:',
			'importModal.preview.actionMerge' => 'Merge',
			'importModal.preview.actionClarify' => 'Send to review',
			'importModal.preview.actionCreateNew' => 'Add separately',
			'importModal.preview.actionSkip' => 'Skip',
			'importModal.preview.matchPercentBadge' => ({required num percent}) => '${percent}% match',
			'importModal.preview.ratingLabel' => ({required num score}) => 'Score: ${score}',
			'importModal.preview.emptyFilter' => 'No titles match the current filters',
			'importModal.preview.cancel' => 'Cancel',
			'importModal.preview.commitButton' => ({required num count}) => 'Import selected (${count})',
			'importModal.preview.committing' => 'Importing...',
			'importModal.preview.presetAll' => 'Select all',
			'importModal.preview.presetNone' => 'None',
			'importModal.preview.presetOnlyCompletedGame' => 'Only completed',
			'importModal.preview.presetOnlyCompletedVideo' => 'Only watched',
			'importModal.preview.presetOnlyCompletedReading' => 'Only read',
			'importModal.preview.presetOnlyCompletedMixed' => 'Only completed',
			'importModal.preview.hintOnlyCompletedGame' => '«Completed» is checked by default. Add the rest manually.',
			'importModal.preview.hintOnlyCompletedVideo' => '«Watched» is checked by default. Add the rest manually.',
			'importModal.preview.hintOnlyCompletedReading' => '«Read» is checked by default. Add the rest manually.',
			'importModal.preview.hintOnlyCompletedMixed' => 'Completed titles are checked by default. Add the rest manually.',
			'importModal.preview.statuses.game.inProgress' => 'Playing',
			'importModal.preview.statuses.game.completed' => 'Completed',
			'importModal.preview.statuses.game.planned' => 'Plan to play',
			'importModal.preview.statuses.game.onHold' => 'On hold',
			'importModal.preview.statuses.game.dropped' => 'Dropped',
			'importModal.preview.statuses.video.inProgress' => 'Watching',
			'importModal.preview.statuses.video.completed' => 'Watched',
			'importModal.preview.statuses.video.planned' => 'Plan to watch',
			'importModal.preview.statuses.video.onHold' => 'On hold',
			'importModal.preview.statuses.video.dropped' => 'Dropped',
			'importModal.preview.statuses.reading.inProgress' => 'Reading',
			'importModal.preview.statuses.reading.completed' => 'Read',
			'importModal.preview.statuses.reading.planned' => 'Plan to read',
			'importModal.preview.statuses.reading.onHold' => 'On hold',
			'importModal.preview.statuses.reading.dropped' => 'Dropped',
			'importModal.preview.statuses.mixed.inProgress' => 'Reading / Watching',
			'importModal.preview.statuses.mixed.completed' => 'Completed',
			'importModal.preview.statuses.mixed.planned' => 'Planned',
			'importModal.preview.statuses.mixed.onHold' => 'On hold',
			'importModal.preview.statuses.mixed.dropped' => 'Dropped',
			'importModal.preview.unnamedList' => 'List',
			'importModal.preview.hoursShort' => ({required String hours}) => '${hours} h',
			'importModal.preview.notStarted' => 'Not started',
			'importModal.preview.chapterPrefix' => 'Ch.',
			'importModal.preview.episodePrefix' => 'Ep.',
			'importModal.preview.progressOfTotal' => ({required String unit, required int count, required int total}) => '${unit} ${count} of ${total}',
			'importModal.preview.visibleSelectionSummary' => ({required int visible, required int selected}) => '${visible} in list · ${selected} selected',
			'importModal.preview.statusFilter' => ({required String status}) => 'Status: ${status}',
			'importModal.preview.siteFilter' => ({required String site}) => 'Site: ${site}',
			'importModal.preview.sortDefault' => 'Default',
			'importModal.preview.sortTitle' => 'Title A–Z',
			'importModal.preview.sortSite' => 'Site',
			'importModal.preview.nothingFound' => 'Nothing found.',
			'importModal.preview.clearFilters' => 'Clear filters',
			'importModal.preview.importInstructions' => 'Choose what to move into your library. You can change statuses before importing.',
			'importModal.preview.foundCaption' => 'Found',
			'importModal.preview.selectedCaption' => 'Selected',
			'importModal.preview.searchTitleOrOriginal' => 'Search by title or original title',
			'importModal.preview.allSitesCount' => ({required int count}) => 'All sites (${count})',
			'importModal.preview.filterAll' => 'All',
			'importModal.preview.filterOnlyNew' => 'Only new',
			'importModal.preview.filterNeedsReview' => 'Needs review',
			'importModal.preview.removedWarning' => ({required String status}) => '⚠ Removed titles will be added as “${status}”',
			'importModal.preview.importingCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: 'Importing… ${count} title', other: 'Importing… ${count} titles', ), 
			'importModal.preview.nothingSelected' => 'Nothing selected',
			'importModal.preview.willImportCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} title will be added', other: '${count} titles will be added', ), 
			'importModal.preview.selectGroupsOrTitles' => 'Select groups on the left or titles on the right',
			'importModal.preview.importCountButton' => ({required int count}) => 'Import (${count})',
			'importModal.preview.quickActions' => 'Quick actions',
			'importModal.preview.chapterUnit' => 'ch.',
			'importModal.preview.episodeUnit' => 'ep.',
			'importsFlow.letterboxdWarning' => 'Every selected film is marked as watched by default. Choose a diary, watched or ratings export. Watchlists are unsupported.',
			'importsFlow.letterboxdWatchlist' => 'This looks like a watchlist. Choose diary.csv, watched.csv or ratings.csv instead.',
			'importsFlow.steamFile' => 'Choose a Steam GetOwnedGames JSON file. The response.games or games array should contain appid and name for each game. playtime_forever is optional and uses minutes. For a prepared CSV, choose Custom file and include title and type columns with game as the type.',
			'importsFlow.fileFormat' => 'Choose the file format',
			'importsFlow.emptyFile' => 'No titles found. Check the export format and choose another file.',
			'importsFlow.summary' => ({required int total, required int accepted, required int rejected}) => 'File records ${total} · Accepted ${accepted} · Rejected ${rejected}',
			'importsFlow.report' => 'File review',
			'importsFlow.csv' => ({required int position, required String reason}) => 'CSV record ${position} · ${reason}',
			'importsFlow.json' => ({required int position, required String reason}) => 'JSON index ${position} · ${reason}',
			'importsFlow.csvHint' => 'The first record after the header is 1. Blank lines are ignored.',
			'importsFlow.jsonHint' => 'The first array entry has index 0.',
			'importsFlow.missingTitle' => 'Missing title',
			'importsFlow.unknownType' => 'Missing or unknown media type',
			'importsFlow.invalidRecord' => 'Expected a JSON object',
			'importsFlow.invalidRow' => 'Invalid record',
			'importsFlow.limited' => ({required int count}) => 'Showing the first ${count} rejected records.',
			'importsFlow.retry' => 'Choose a corrected file',
			'importsFlow.review' => 'Review accepted records',
			'jobsFlow.removed' => 'Removed from group',
			'jobsFlow.restore' => 'Restore',
			'jobsFlow.additions' => 'Will be added',
			'jobsFlow.existing' => 'Already in the group',
			'jobsFlow.sending' => 'Requesting cancellation…',
			'jobsFlow.requested' => 'Cancellation requested. Waiting for the result.',
			'jobsFlow.noResponse' => 'No response to the cancellation request.',
			'jobsFlow.jobGone' => 'The server could not find this job to cancel.',
			'jobsFlow.denied' => 'You do not have permission to cancel this job.',
			'jobsFlow.rejected' => ({required int status}) => 'Cancellation could not be confirmed (HTTP ${status}).',
			'jobsFlow.unverified' => 'Waiting for a job status update.',
			'jobsFlow.retry' => 'Retry cancellation',
			'library.collectionLabel' => 'Media library',
			'library.emptyHint' => 'Try another filter or add your first title.',
			'library.emptyTitle' => 'Nothing found',
			'library.filtersLabel' => 'Library filters',
			'library.searchPlaceholder' => 'Search library',
			'library.resultCount' => ({required num count}) => 'Total: ${count}',
			'library.resultCountWithShown' => ({required num total, required num shown}) => 'Total: ${total} (showing ${shown})',
			'mediaDetailUi.languageNames.en' => 'English',
			'mediaDetailUi.languageNames.ja' => 'Japanese',
			'mediaDetailUi.languageNames.ko' => 'Korean',
			'mediaDetailUi.languageNames.zh' => 'Chinese',
			'mediaDetailUi.languageNames.ru' => 'Russian',
			'mediaDetailUi.languageNames.fr' => 'French',
			'mediaDetailUi.languageNames.es' => 'Spanish',
			'mediaDetailUi.languageNames.de' => 'German',
			'mediaDetailUi.languageNames.it' => 'Italian',
			'mediaDetailUi.languageNames.pt' => 'Portuguese',
			'mediaDetailUi.countryNames.US' => 'United States',
			'mediaDetailUi.countryNames.JP' => 'Japan',
			'mediaDetailUi.countryNames.KR' => 'South Korea',
			'mediaDetailUi.countryNames.CN' => 'China',
			'mediaDetailUi.countryNames.RU' => 'Russia',
			'mediaDetailUi.countryNames.FR' => 'France',
			'mediaDetailUi.countryNames.ES' => 'Spain',
			'mediaDetailUi.countryNames.DE' => 'Germany',
			'mediaDetailUi.countryNames.IT' => 'Italy',
			'mediaDetailUi.countryNames.PT' => 'Portugal',
			'mediaDetailUi.countryNames.GB' => 'United Kingdom',
			'mediaDetailUi.countryNames.CA' => 'Canada',
			'mediaDetailUi.sections' => 'Sections',
			'mediaDetailUi.episodeNumber' => ({required int episode}) => 'E${episode}',
			'mediaDetailUi.seasonEpisodeNumber' => ({required int season, required int episode}) => 'S${season}E${episode}',
			'mediaDetailUi.aniListName' => 'AniList',
			'mediaDetailUi.linkedSourceIdExample' => '35160--slug',
			'mediaDetailUi.releaseYear' => ({required int year}) => '${year}',
			'mediaDetailUi.publicationDate' => 'Publication date',
			'mediaDetailUi.tags' => 'Tags',
			'mediaDetailUi.gameComingSoon' => 'Coming Soon',
			'mediaDetailUi.gameEarlyAccess' => 'Early Access',
			'mediaDetailUi.gameFullRelease' => 'Full Release',
			'mediaDetailUi.bookEdition.heading' => 'Publication',
			'mediaDetailUi.bookEdition.publisher' => 'Publisher',
			'mediaDetailUi.bookEdition.totalPages' => 'Total pages',
			'mediaDetailUi.bookEdition.pageCount' => ({required int count}) => '${count} pages',
			'mediaDetailUi.bookEdition.published' => 'Published',
			'mediaDetailUi.bookEdition.language' => 'Language',
			'mediaDetailUi.bookEdition.defaultFormat' => 'E-book / Print',
			'mediaDetailUi.bookEdition.copyIsbn' => 'Copy ISBN',
			'mediaDetailUi.bookEdition.isbnCopied' => 'ISBN copied to clipboard',
			'mediaDetailUi.bookEdition.copied' => 'Copied',
			'mediaDetailUi.bookEdition.copy' => 'Copy',
			'mediaDetailUi.movieStatus.heading' => 'Runtime & Status',
			'mediaDetailUi.movieStatus.minutes' => ({required int minutes}) => '${minutes} min.',
			'mediaDetailUi.movieStatus.approximateRuntime' => ({required int hours, required int minutes}) => '~${hours}h ${minutes}m',
			'mediaDetailUi.movieStatus.quickChange' => 'Quick status change',
			'mediaDetailUi.movieStatus.watchedOn' => 'Watched on:',
			'mediaDetailUi.relations.chooseSource' => 'Choose a source',
			'mediaDetailUi.relations.loadRelated' => 'Load related',
			'mediaDetailUi.relations.loadRecommendations' => 'Get recommendations',
			'mediaDetailUi.relations.relatedSource' => 'Related source',
			'mediaDetailUi.relations.sourceValue' => ({required String name}) => 'Source: ${name}',
			'mediaDetailUi.relations.retry' => 'Try again',
			'mediaDetailUi.relations.empty' => 'No related titles found.',
			'mediaDetailUi.relations.offline' => 'Go online to load related titles.',
			'mediaDetailUi.relations.unavailable' => 'No enabled source provides related titles for this work.',
			'mediaDetailUi.relink.hint' => 'Find the same title in another provider and attach it to this record.',
			'mediaDetailUi.relink.titlePlaceholder' => 'Title name…',
			'mediaDetailUi.relink.searchProvider' => 'Search in provider',
			'mediaDetailUi.relink.currentSource' => 'Current source',
			'mediaDetailUi.relink.tooShort' => 'Type at least 2 characters.',
			'mediaDetailUi.relink.empty' => 'Nothing found. Try another title.',
			'mediaDetailUi.relink.link' => 'Link',
			'mediaDetailUi.fillMissing.cover' => 'Cover',
			'mediaDetailUi.fillMissing.found' => 'found',
			'mediaDetailUi.fillMissing.release' => 'Release Date',
			'mediaDetailUi.fillMissing.end' => 'End Date',
			'mediaDetailUi.fillMissing.duration' => 'Duration',
			'mediaDetailUi.fillMissing.minutes' => ({required int minutes}) => '${minutes} min',
			'mediaDetailUi.fillMissing.pageCount' => 'Page Count',
			'mediaDetailUi.fillMissing.pages' => ({required int count}) => '${count} p.',
			'mediaDetailUi.fillMissing.chapterCount' => 'Chapter Count',
			'mediaDetailUi.fillMissing.chapters' => ({required int count}) => '${count} ch.',
			'mediaDetailUi.fillMissing.cast' => 'Cast',
			_ => null,
		} ?? switch (path) {
			'mediaDetailUi.fillMissing.preview' => 'Preview missing fields',
			'mediaDetailUi.fillMissing.checking' => 'Checking source...',
			'mediaDetailUi.fillMissing.allFilled' => '✓ All main fields are already filled.',
			'mediaDetailUi.fillMissing.noSourceData' => 'no data in source',
			'mediaDetailUi.fillMissing.willFill' => 'will fill',
			'mediaDetailUi.creator.averageScore' => ({required String score}) => 'Average score: ${score}',
			'mediaDetailUi.creator.searchOtherWorks' => 'Search other works',
			'mediaDetailUi.creator.inLibrary' => 'In your library:',
			'mediaDetailUi.creator.completed' => 'Completed:',
			'mediaDetailUi.voice' => 'voice',
			'navigation.anime' => 'Anime',
			'navigation.appName' => 'Tsundoku',
			'navigation.book' => 'Books',
			'navigation.brand' => 'Media tracker',
			'navigation.calendar' => 'Calendar',
			'navigation.create' => 'Add media',
			'navigation.game' => 'Games',
			'navigation.goals' => 'Goals',
			'navigation.history' => 'History',
			'navigation.home' => 'Home',
			'navigation.lists' => 'Lists',
			'navigation.mainLabel' => 'Main navigation',
			'navigation.manga' => 'Manga',
			'navigation.movie' => 'Movies',
			'navigation.seasons' => 'Seasons',
			'navigation.settings' => 'Settings',
			'navigation.stats' => 'Statistics',
			'navigation.toolsLabel' => 'Tools',
			'navigation.tvshow' => 'TV Shows',
			'navigation.presetComics' => 'Comics',
			'navigation.presetLightNovels' => 'Light Novels',
			'profileFlow.removeActive' => ({required String name}) => 'Remove the active connection “${name}”?',
			'profileFlow.chooseNext' => 'The current session will end. You can then select another server or enter an address.',
			'profileFlow.remoteClose' => 'Only the client closes. The server keeps running.',
			'profileFlow.forbidden' => 'Access denied',
			'profileFlow.sourcesDenied' => 'Permission to read the source list was denied.',
			'progress.completedBadge' => 'Completed',
			'progress.doneMinutes' => ({required String verb, required String minutes}) => '${verb} ${minutes} min',
			'progress.durationH' => ({required num hours}) => '${hours} h',
			'progress.durationHM' => ({required num hours, required num minutes}) => '${hours} h ${minutes} min',
			'progress.durationM' => ({required num minutes}) => '${minutes} min',
			'progress.finishAt' => ({required String date, required num days}) => 'finish ~${date} (${days} d)',
			'progress.finishedOn' => 'Finished on',
			'progress.manualInputTitle' => 'Click to enter number',
			'progress.minShort' => 'min',
			'progress.minutesValue' => ({required num minutes}) => '${minutes} min',
			'progress.paceLabel' => 'Pace',
			'progress.pacePerDay' => ({required String unit}) => '${unit}/day',
			'progress.playedVerb' => 'Played',
			'progress.readVerb' => 'Read',
			'progress.remainPlayVerb' => 'To finish',
			'progress.remainReadVerb' => 'Left to read',
			'progress.remainWatchVerb' => 'Left to watch',
			'progress.remainingOf' => ({required num remaining, required num total}) => '${remaining} of ${total} left',
			'progress.remainingTimeLabel' => 'Remaining',
			'progress.seasonEpisodesSummary' => ({required String season, required String count}) => '${season}: ${count}',
			'progress.seasonN' => ({required num n}) => 'Season ${n}',
			'progress.seasonProgressSummary' => ({required String season, required int current, required int total}) => '${season} · ${current}/${total}',
			'progress.startButton' => 'Start',
			'progress.startChapters' => 'Start with chapter 1',
			'progress.startGeneric' => 'Take the first step',
			'progress.startHours' => 'Log your first hours',
			'progress.startPages' => 'Start with page 1',
			'progress.startSeries' => 'Start with episode 1',
			'progress.totalDuration' => ({required String time}) => '${time} total',
			'progress.totalTimeLabel' => 'Total',
			'progress.unitAndTotalDuration' => ({required String noun, required String unitDuration, required String totalDuration}) => '${noun} ${unitDuration} · ${totalDuration} total',
			'progress.unitDuration' => ({required String noun, required String minutes}) => '${noun} ${minutes}',
			'progress.unitNounChapter' => 'Chapter',
			'progress.unitNounPage' => 'Page',
			'progress.unitNounSeries' => 'Episode',
			'progress.unitShortCh' => 'ch.',
			'progress.unitShortEp' => 'ep.',
			'progress.unitShortH' => 'h',
			'progress.unitShortPg' => 'pp.',
			'progress.unitsChapters' => 'Chapters',
			'progress.unitsEpisodes' => 'Episodes',
			'progress.unitsHours' => 'Hours',
			'progress.unitsPages' => 'Pages',
			'progress.watchedVerb' => 'Watched',
			'recoFlow.notLoaded' => 'Recommendations have not been requested yet.',
			'recoFlow.load' => ({required Object source}) => 'Load from ${source}',
			'recoFlow.refresh' => ({required Object source}) => 'Refresh from ${source}',
			'recoFlow.failed' => 'Could not load recommendations. Try again.',
			'recoFlow.offline' => 'Go online to load recommendations.',
			'recoFlow.unavailable' => 'No enabled source can recommend titles for this work.',
			'recoFlow.sourcesFailed' => 'Could not check the available sources.',
			'recoFlow.cannotOpen' => 'This recommendation could not be opened.',
			'searchAliases.title' => 'Quick search aliases',
			'searchAliases.description' => ({required String backslash}) => 'Put a command starting with / or ${backslash} anywhere in your query. Join category and source aliases with a hyphen. Double the slash at the start of a word to search for it literally.',
			'searchAliases.examples' => ({required String backslash}) => '${backslash}gm-steam Hollow    /an Frieren    ${backslash}steam Hollow    Hollow /game',
			'searchAliases.defaults.gm' => 'game',
			'searchAliases.defaults.game' => 'game',
			'searchAliases.defaults.games' => 'game',
			'searchAliases.defaults.игры' => 'game',
			'searchAliases.defaults.an' => 'anime',
			'searchAliases.defaults.anime' => 'anime',
			'searchAliases.defaults.аниме' => 'anime',
			'searchAliases.defaults.mg' => 'manga',
			'searchAliases.defaults.manga' => 'manga',
			'searchAliases.defaults.манга' => 'manga',
			'searchAliases.defaults.bk' => 'book',
			'searchAliases.defaults.book' => 'book',
			'searchAliases.defaults.books' => 'book',
			'searchAliases.defaults.книги' => 'book',
			'searchAliases.defaults.mv' => 'movie',
			'searchAliases.defaults.movie' => 'movie',
			'searchAliases.defaults.movies' => 'movie',
			'searchAliases.defaults.фильмы' => 'movie',
			'searchAliases.defaults.tv' => 'tvshow',
			'searchAliases.defaults.series' => 'tvshow',
			'searchAliases.defaults.сериалы' => 'tvshow',
			'searchAliases.defaults.steam' => 'steam',
			'searchAliases.defaults.anilist' => 'anilist',
			'searchAliases.defaults.animelib' => 'animelib',
			'searchAliases.defaults.mangalib' => 'mangalib',
			'searchAliases.defaults.hentailib' => 'hentailib',
			'searchAliases.defaults.shikimori' => 'shikimori',
			'searchAliases.defaults.anixart' => 'anixart',
			'searchAliases.defaults.rawg' => 'rawg',
			'searchAliases.defaults.tmdb' => 'tmdb',
			'searchAliases.defaults.openlibrary' => 'openlibrary',
			'searchAliases.defaults.livelib' => 'livelib',
			'searchAliases.defaults.kitsu' => 'kitsu',
			'searchAliases.defaults.mangadex' => 'mangadex',
			'searchAliases.defaults.mangaupdates' => 'mangaupdates',
			'searchAliases.categories' => ({required int count}) => 'Categories (${count})',
			'searchAliases.sources' => ({required int count}) => 'Sources (${count})',
			'searchAliases.reset' => 'Reset',
			'searchAliases.resetHint' => 'Restore default search aliases',
			'searchAliases.autoExternalSearch' => 'Automatically search external sources when the library has no matches',
			'searchAliases.add' => ({required String target}) => 'Add alias for ${target}',
			'searchAliases.remove' => ({required String alias}) => 'Remove alias ${alias}',
			'searchAliases.placeholder' => 'Alias',
			'searchAliases.invalid' => 'Enter an alias without spaces, hyphens, or slashes.',
			'searchAliases.duplicate' => 'This alias is already in use.',
			'searchAliases.invalidConfig' => 'The settings file contains invalid or duplicate search aliases.',
			'searchFlow.incomplete' => ({required String categories}) => 'Incomplete search results for ${categories}',
			'searchFlow.retry' => 'Retry affected categories',
			'searchFlow.wait' => 'Searching…',
			'searchModal.actions.addToLibrary' => 'Add',
			'searchModal.actions.addingToLibrary' => 'Adding…',
			'searchModal.added' => 'Added',
			'searchModal.allCategories' => 'All',
			'searchModal.allSources' => 'All / By priority',
			'searchModal.badgeIsbn' => 'ISBN',
			'searchModal.badgeLink' => 'Link',
			'searchModal.categoriesLabel' => 'Search categories',
			'searchModal.close' => 'Close',
			'searchModal.commandHint' => 'Search commands',
			'searchModal.commandSettings' => 'Customize search aliases',
			'searchModal.removeFilter' => ({required String name}) => 'Remove ${name} filter',
			'searchModal.quickSearchTitle' => 'Quick Search',
			'searchModal.quickSearchExternal' => 'Search external sources',
			'searchModal.searchExternalFor' => ({required String query}) => 'Search external sources for “${query}”',
			'searchModal.settingsAndSections' => 'Settings and sections',
			'searchModal.settingsScope' => 'Settings only',
			'searchModal.externalResults' => 'External sources',
			'searchModal.inspectorOpen' => 'Enter — Open',
			'searchModal.inspectorDetails' => 'Enter — View details',
			'searchModal.backToLocal' => 'Back to library search',
			'searchModal.createManually' => 'Add manually',
			'searchModal.quickSearchRecent' => 'Recent activity',
			'searchModal.quickSearchShortcuts' => '↑↓ Select · Enter Open · Tab Command · Shift+Enter External · Esc Close',
			'searchModal.quickSearchNoCommands' => 'No matching commands',
			'searchModal.quickSearchMatched' => ({required String title}) => 'Also known as ${title}',
			'searchModal.quickSearchReading' => 'Reading',
			'searchModal.quickSearchWatching' => 'Watching',
			'searchModal.quickSearchPlaying' => 'Playing',
			'searchModal.quickSearchParts' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} part', other: '${count} parts', ), 
			'searchModal.offlineDatabaseName' => ({required String name}) => '💾 ${name} (Offline)',
			'searchModal.countUnits.anime' => 'ep.',
			'searchModal.countUnits.book' => 'pp.',
			'searchModal.countUnits.game' => 'h',
			'searchModal.countUnits.manga' => 'ch.',
			'searchModal.countUnits.movie' => 'min',
			'searchModal.countUnits.tvshow' => 'ep.',
			'searchModal.creatorFilter' => ({required String name}) => 'Creator filter: ${name}',
			'searchModal.directLinkError' => 'Could not find title by direct link.',
			'searchModal.duplicateBaseTitle' => 'base title match',
			'searchModal.duplicateCancel' => 'Cancel',
			'searchModal.duplicateDescription' => 'This title seems to already be added from another source. What should we do?',
			'searchModal.duplicateExactName' => 'exact title match',
			'searchModal.duplicateMerge' => 'Merge into existing',
			'searchModal.duplicateSameSource' => 'same source record',
			'searchModal.duplicateSeparate' => 'Create separate entry',
			'searchModal.duplicateTitle' => 'Title is already in the library',
			'searchModal.emptyHint' => 'Try a different query or switch categories.',
			'searchModal.emptyQueryHint' => 'At least 2 characters — results come from external databases.',
			'searchModal.emptyQueryTitle' => 'Enter a title to search…',
			'searchModal.emptyTitle' => 'Nothing found',
			'searchModal.errorHint' => 'Check your connection or try a different query.',
			'searchModal.eyebrow' => 'External databases',
			'searchModal.foundViaDirectLink' => '✓ Found via direct link',
			'searchModal.goToTitle' => 'Go to title',
			'searchModal.inLibrary' => 'In library',
			'searchModal.inputLabel' => 'Search titles',
			'searchModal.mergeConflictToast' => 'This source is already linked to the existing entry',
			'searchModal.mergeToast' => 'Source linked and data merged',
			'searchModal.placeholder' => ({required String category}) => 'Search: ${category}…',
			'searchModal.preview' => 'Details',
			'searchModal.refreshResultsTooltip' => 'Force refresh (bypass cache)',
			'searchModal.resetCreatorFilter' => 'Back to a regular search',
			'searchModal.searching' => 'Searching…',
			'searchModal.showMoreCount' => ({required num count}) => 'Show more (${count})',
			'searchModal.sourceLabel' => 'Source',
			'searchModal.title' => 'Search titles',
			'searchModal.unknownAuthor' => 'Unknown author',
			'searchModal.unsupportedLinkError' => 'Unsupported domain for direct link search.',
			'selectFlow.select' => 'Select titles',
			'selectFlow.selected' => ({required int count}) => 'Selected — ${count}',
			'selectFlow.individual' => 'Select individual titles. All matches and section selections respect active filters, including titles beyond the preview. Groups are excluded. Filtering out a title clears its selection.',
			'selectFlow.group' => ({required String name}) => 'Group unavailable for selection — ${name}',
			'selectFlow.add' => 'Add to list',
			'selectFlow.choose' => 'Choose a manual list',
			'selectFlow.empty' => 'Create a manual list in Lists first. Smart lists use rules.',
			'selectFlow.confirmed' => ({required String name, required int count, required int total}) => 'Confirmed in “${name}” — ${count} of ${total}',
			'selectFlow.unconfirmed' => ({required int count}) => 'Unconfirmed — ${count}',
			'selectFlow.pending' => ({required int count}) => 'Not sent — ${count}',
			'selectFlow.stop' => 'Stop after this title',
			'selectFlow.stopping' => 'Finishing the current request…',
			'selectFlow.changed' => 'Selection changed. Close this window and review the selected titles.',
			'selectFlow.matches' => 'All matches',
			'selectFlow.section' => ({required String name}) => 'Select section — ${name}',
			'selectFlow.waiting' => 'Waiting for all matches…',
			'serverConnect.title' => 'Connect to a Tsundoku server',
			'serverConnect.subtitle' => 'Choose a saved server or enter its address.',
			'serverConnect.savedServers' => 'Saved servers',
			'serverConnect.refreshStatus' => 'Refresh status',
			'serverConnect.editConnection' => 'Edit connection',
			'serverConnect.newConnection' => 'New connection',
			'serverConnect.cancel' => 'Cancel',
			'serverConnect.nameLabel' => 'Name (optional)',
			'serverConnect.nameExample' => 'For example, Home NAS',
			'serverConnect.urlLabel' => 'Server URL',
			'serverConnect.localUrlPlaceholder' => 'http://192.168.1.50:5000',
			'serverConnect.remoteUrlPlaceholder' => 'https://tsundoku.example.org',
			'serverConnect.tokenPlaceholder' => 'tsk_live_...',
			'serverConnect.tokenLabel' => 'API token (optional)',
			'serverConnect.connectAndSave' => 'Connect and save',
			'serverConnect.discover' => 'Find local server',
			'serverConnect.online' => 'Online',
			'serverConnect.needsToken' => 'Token required',
			'serverConnect.offline' => 'Offline',
			'serverConnect.checking' => 'Checking…',
			'serverConnect.connect' => 'Connect',
			'serverConnect.edit' => 'Edit',
			'serverConnect.delete' => 'Delete',
			'serverConnect.enterUrl' => 'Enter a valid server URL, such as https://tsundoku.example.org.',
			'serverConnect.unavailable' => 'The server is unavailable.',
			'serverConnect.profileUnavailable' => ({required String name, required String reason}) => 'Could not connect to ${name}. ${reason}',
			'serverConnect.notFound' => 'Could not find a local server.',
			'serverConnect.serverName' => 'Tsundoku server',
			'serverConnect.localServer' => 'Local server',
			'serverConnect.localPort' => ({required int port}) => 'Port ${port}',
			'serverConnect.tokenRequired' => 'A valid API token is required.',
			'serverConnect.insecureToken' => 'Use HTTPS to send an API token to a remote server.',
			'serverConnect.serverStatusCode' => ({required int code}) => 'The server returned status ${code}.',
			'serverConnect.serverSwitched' => 'Server switched',
			'serverConnect.editServer' => 'Edit server',
			'serverConnect.addTsundokuServer' => 'Add Tsundoku server',
			'serverConnect.serverAddressWithPort' => 'Server address (URL:port)',
			'serverConnect.connectionSaved' => 'Connection saved',
			'serverConnect.activeServerUpdated' => 'The active server was updated.',
			'serverConnect.serversAndConnections' => 'Servers and connections',
			'serverConnect.serversAndConnectionsDescription' => 'Connect to a local or remote Tsundoku server. Switching clears the cache and loads the selected library immediately.',
			'serverConnect.addServer' => 'Add server',
			'serverConnect.currentConnection' => 'Current connection',
			'serverConnect.activeConnection' => 'Active',
			'serverConnect.switchServer' => 'Switch',
			'settings.storageCheckAgain' => 'Check again',
			'settings.storageUnconfirmed' => 'Settings accepted. The server has not confirmed the selected folder yet.',
			'settings.storageApplying' => 'Restarting the server...',
			'settings.storageConfirm' => 'Start',
			'settings.storageCustom' => 'Custom path',
			'settings.storageDefault' => 'Default (System folder)',
			'settings.storagePortable' => 'Near application (Portable mode)',
			'settings.storageSetupRequired' => 'Welcome to Tsundoku! Where to store your data?',
			'settingsModal.apiTokens.badgeAllEndpoints' => 'All endpoints',
			'settingsModal.apiTokens.badgeExceptPrefix' => ({required String scopes}) => 'Except: ${scopes}',
			'settingsModal.apiTokens.badgeFullAccess' => 'Full access',
			'settingsModal.apiTokens.badgeNoOps' => 'No operations',
			'settingsModal.apiTokens.badgeOnlyPrefix' => ({required String scopes}) => 'Only: ${scopes}',
			'settingsModal.apiTokens.cancel' => 'Cancel',
			'settingsModal.apiTokens.closeModal' => 'I\'ve saved the token',
			'settingsModal.apiTokens.copied' => 'Copied!',
			'settingsModal.apiTokens.copyToken' => 'Copy',
			'settingsModal.apiTokens.createButton' => 'Generate new token',
			'settingsModal.apiTokens.created' => 'Created',
			'settingsModal.apiTokens.createdAtValue' => ({required String date}) => 'Created: ${date}',
			'settingsModal.apiTokens.createdToast' => 'Token created successfully',
			'settingsModal.apiTokens.description' => 'Use tokens for integration with Home Assistant, Telegram bots, automation scripts, and external apps.',
			'settingsModal.apiTokens.docsButton' => 'API Documentation (/api/docs)',
			'settingsModal.apiTokens.editButton' => 'Edit permissions',
			'settingsModal.apiTokens.editModalTitle' => 'Configure Token Permissions',
			'settingsModal.apiTokens.emptyState' => 'You don\'t have any active API tokens yet',
			'settingsModal.apiTokens.endpointRuleLabel' => 'Endpoint Access',
			'settingsModal.apiTokens.expiresAt' => 'Expires',
			'settingsModal.apiTokens.expiresAtValue' => ({required String date}) => 'Expires: ${date}',
			'settingsModal.apiTokens.expiresInDaysLabel' => 'Expiration (days, optional)',
			'settingsModal.apiTokens.expiresInDaysPlaceholder' => 'No expiration',
			'settingsModal.apiTokens.generateSubmit' => 'Generate',
			'settingsModal.apiTokens.generating' => 'Generating...',
			'settingsModal.apiTokens.lastUsed' => 'Last used',
			'settingsModal.apiTokens.lastUsedValue' => ({required String date}) => 'Last used: ${date}',
			'settingsModal.apiTokens.modalTitle' => 'New Access Token',
			'settingsModal.apiTokens.nameLabel' => 'Token Name',
			'settingsModal.apiTokens.namePlaceholder' => 'e.g. Home Assistant in living room',
			'settingsModal.apiTokens.neverExpires' => 'Never',
			'settingsModal.apiTokens.neverUsed' => 'Never',
			'settingsModal.apiTokens.opDelete' => 'Delete (DELETE)',
			'settingsModal.apiTokens.opDeleteShort' => 'Delete',
			'settingsModal.apiTokens.opRead' => 'Read (GET)',
			'settingsModal.apiTokens.opReadShort' => 'Read',
			'settingsModal.apiTokens.opWrite' => 'Write & Edit (POST / PUT / PATCH)',
			'settingsModal.apiTokens.opWriteShort' => 'Write',
			'settingsModal.apiTokens.operationsLabel' => 'Allowed Operations',
			'settingsModal.apiTokens.policyDescription' => 'Controls which network connections require an Authorization or X-Api-Key token.',
			'settingsModal.apiTokens.policyModes.alwaysDesc' => 'Maximum protection: a token is required for every request, including this PC.',
			'settingsModal.apiTokens.policyModes.alwaysTitle' => 'Always (including this PC)',
			'settingsModal.apiTokens.policyModes.disabledDesc' => 'Access is open without a token. If a token is provided, its permissions are still checked.',
			'settingsModal.apiTokens.policyModes.disabledTitle' => 'Do not require (Disabled)',
			'settingsModal.apiTokens.policyModes.externalOnlyDesc' => 'This PC (localhost) works without a token; all other devices require a token.',
			'settingsModal.apiTokens.policyModes.externalOnlyTitle' => 'All external connections (LAN & Internet)',
			'settingsModal.apiTokens.policyModes.publicIpOnlyDesc' => 'Local PC and home Wi-Fi (LAN) work without a token; internet connections require a token.',
			'settingsModal.apiTokens.policyModes.publicIpOnlyTitle' => 'Public IPs only (Internet)',
			'settingsModal.apiTokens.policySavedToast' => 'Access policy updated',
			'settingsModal.apiTokens.policyTitle' => 'Token Check Mode (Require Token)',
			'settingsModal.apiTokens.revokeButton' => 'Revoke',
			'settingsModal.apiTokens.revokeConfirmText' => 'All applications using this token will instantly lose access.',
			'settingsModal.apiTokens.revokeConfirmTitle' => 'Revoke token?',
			'settingsModal.apiTokens.revokedToast' => 'Token revoked successfully',
			'settingsModal.apiTokens.revoking' => 'Revoking...',
			'settingsModal.apiTokens.ruleAll' => 'All sections',
			'settingsModal.apiTokens.ruleAllowList' => 'Selected only',
			'settingsModal.apiTokens.ruleDenyList' => 'All except selected',
			'settingsModal.apiTokens.saveChanges' => 'Save permissions',
			'settingsModal.apiTokens.savingChanges' => 'Saving...',
			'settingsModal.apiTokens.scopes.calendar' => 'Calendar',
			'settingsModal.apiTokens.scopes.external' => 'External search',
			'settingsModal.apiTokens.scopes.goals' => 'Goals',
			'settingsModal.apiTokens.scopes.history' => 'History',
			'settingsModal.apiTokens.scopes.jobs' => 'Background jobs',
			'settingsModal.apiTokens.scopes.lists' => 'Lists',
			'settingsModal.apiTokens.scopes.media' => 'Library',
			'settingsModal.apiTokens.scopes.seasons' => 'Seasons & episodes',
			'settingsModal.apiTokens.scopes.settings' => 'Settings',
			'settingsModal.apiTokens.scopes.system' => 'System & logs',
			'settingsModal.apiTokens.scopesLabel' => 'API Sections',
			'settingsModal.apiTokens.scopesValidationError' => 'Select at least one API section.',
			'settingsModal.apiTokens.selfLockoutAutoCreateButton' => 'Create token and bind to profile',
			'settingsModal.apiTokens.selfLockoutBoundToast' => 'Token created and bound to active profile',
			'settingsModal.apiTokens.selfLockoutConfirmOnlyButton' => 'Enable without binding',
			'settingsModal.apiTokens.selfLockoutDesc' => 'The current connection profile does not have an API token yet. Enabling "Always" without a token will lock the UI out until a token is entered manually.',
			'settingsModal.apiTokens.selfLockoutTitle' => 'No API token in active profile',
			'settingsModal.apiTokens.title' => 'API & Access',
			'settingsModal.apiTokens.updatedToast' => 'Token permissions updated',
			'settingsModal.apiTokens.warningText' => 'Be sure to copy this token now. For security reasons, you will never be able to see it again!',
			'settingsModal.apiTokens.warningTitle' => 'Warning!',
			'settingsModal.apiTokens.invalidExpirationDays' => 'Enter a valid number of days (a positive whole number).',
			'settingsModal.appearance.blurredCoverSources' => 'Blur covers by source',
			'settingsModal.appearance.blurredCoverSourcesDescription' => 'Covers from selected sources blur automatically. Right-click a cover to change the setting for that title.',
			'settingsModal.appearance.coverBlurPicker.selectAdult' => 'Select 18+ (HentaiLib, SlashLib)',
			'settingsModal.appearance.coverBlurPicker.clearAll' => 'Clear all',
			'settingsModal.appearance.coverBlurPicker.selectedCount' => ({required int count}) => 'Selected: ${count}',
			'settingsModal.appearance.coverBlurPicker.libPlatforms' => 'Lib platforms',
			'settingsModal.appearance.coverBlurPicker.animeManga' => 'Anime and manga',
			'settingsModal.appearance.coverBlurPicker.otherMedia' => 'Movies, games, and books',
			'settingsModal.appearance.quotesNotesTitle' => 'Quotes and notes',
			'settingsModal.appearance.quotesNotesStacked' => 'Stacked',
			'settingsModal.appearance.quotesNotesSideBySide' => 'Side by side',
			'settingsModal.appearance.editBlurredCoverSources' => 'Choose sources',
			'settingsModal.appearance.accentColorDescription' => 'Choose the primary color palette and interface accents',
			'settingsModal.appearance.accentColorTitle' => 'Accent color',
			'settingsModal.appearance.appIconDescription' => 'Choose the icon for the app window or browser tab',
			'settingsModal.appearance.appIconTitle' => 'App Icon',
			'settingsModal.appearance.comingSoon' => 'Coming soon',
			'settingsModal.appearance.description' => 'Personalize interface styling and app appearance',
			'settingsModal.appearance.iconAltDescription' => 'Alternative design style',
			'settingsModal.appearance.iconAltTitle' => 'Alternative',
			'settingsModal.appearance.iconDefaultDescription' => 'Classic signature icon',
			'settingsModal.appearance.iconDefaultTitle' => 'Default (Tsundoku)',
			'settingsModal.appearance.languageDescription' => 'Choose the primary language for controls and navigation',
			'settingsModal.appearance.languageTitle' => 'Interface Language',
			'settingsModal.appearance.title' => 'Appearance',
			'settingsModal.appearance.russianLanguageName' => 'Русский',
			'settingsModal.appearance.englishLanguageName' => 'English',
			'settingsModal.backup.cancelButton' => 'Cancel',
			'settingsModal.backup.confirmButton' => 'Yes, restore database',
			'settingsModal.backup.confirmModalTitle' => 'Confirm Restore',
			'settingsModal.backup.confirmModalWarning' => 'Are you sure you want to restore data from the selected archive? The current database and all cover files will be overwritten. This action cannot be undone.',
			'settingsModal.backup.confirmationWord' => 'DELETE',
			'settingsModal.backup.dangerZone' => 'Danger Zone',
			'settingsModal.backup.exportButton' => 'Download Backup',
			'settingsModal.backup.exportCsvButton' => 'Download CSV',
			'settingsModal.backup.exportDataDescription' => 'Export titles to JSON or CSV and load them again via Import → Custom. Series progress is a single episode count. Only the current attempt is exported. Use a ZIP backup to preserve repeat history, seasons, covers and attachments.',
			'settingsModal.backup.exportDataTitle' => 'Data Table Export',
			'settingsModal.backup.exportDescription' => 'Creates a complete standalone archive of your media library: SQLite database and all downloaded covers in original quality.',
			'settingsModal.backup.exportJsonButton' => 'Download JSON',
			'settingsModal.backup.exportTitle' => 'Export Backup',
			'settingsModal.backup.exporting' => 'Creating archive...',
			'settingsModal.backup.exportingTable' => 'Exporting...',
			'settingsModal.backup.keepApiKeys' => 'Keep configured API keys',
			'settingsModal.backup.resetButton' => 'Reset data...',
			'settingsModal.backup.resetConfirmButton' => 'Delete entire library',
			'settingsModal.backup.resetDescription' => 'Permanently delete selected categories or clear the entire library.',
			'settingsModal.backup.resetSuccess' => 'Media library reset successfully',
			'settingsModal.backup.resetCategoriesSuccess' => 'Selected categories cleared',
			'settingsModal.backup.resetBatchRequiresUpdate' => 'Update the server to delete several categories at once.',
			'settingsModal.backup.resetSelectAll' => 'Select all categories',
			'settingsModal.backup.resetSelectedButton' => ({required int count}) => 'Delete selected (${count})',
			'settingsModal.backup.resetTitle' => 'Reset Media Library',
			'settingsModal.backup.resetWarning' => 'Permanently deletes all titles, lists, activity history, and covers.',
			'settingsModal.backup.resetting' => 'Resetting media library...',
			'settingsModal.backup.restoreDescription' => 'Restoring will completely replace the current database and saved covers with data from the archive. It is recommended to make a fresh backup first.',
			'settingsModal.backup.restoreSuccess' => 'Database restored successfully. The page will reload...',
			'settingsModal.backup.restoreQueued' => 'Backup verified',
			'settingsModal.backup.restoreRestartDescription' => 'Restart the Tsundoku server to apply the backup. Your current library stays active until then.',
			'settingsModal.backup.restoreTitle' => 'Restore from Backup',
			'settingsModal.backup.restoring' => 'Restoring...',
			'settingsModal.backup.selectFileButton' => 'Restore from file...',
			'settingsModal.backup.selectedFileLabel' => 'Selected file:',
			'settingsModal.backup.title' => 'Backup and Restore',
			'settingsModal.backup.typeToConfirm' => ({required String word}) => 'Type the confirmation word: ${word}',
			'settingsModal.backup.transferTitle' => 'Configuration Transfer (settings.jsonc)',
			'settingsModal.backup.transferDescription' => 'One file with all app settings: window, appearance, import presets, pace, sources and proxies. Export it to move your setup to another device (including your phone), or import a file you saved earlier.',
			'settingsModal.backup.transferExportButton' => 'Export settings.jsonc',
			'settingsModal.backup.transferImportButton' => 'Import settings.jsonc',
			'settingsModal.backup.transferExporting' => 'Exporting…',
			'settingsModal.backup.transferImporting' => 'Applying…',
			'settingsModal.backup.transferImportSuccess' => 'Settings applied',
			'settingsModal.backup.transferImportSuccessDesc' => 'settings.jsonc has been applied here and on the server.',
			'settingsModal.backup.transferImportInvalid' => 'The file is not valid JSON/JSONC.',
			'settingsModal.backup.emptyArchive' => 'The selected archive is empty.',
			'settingsModal.backup.transferExport' => 'Export',
			'settingsModal.backup.transferImport' => 'Import',
			'settingsModal.closeBehavior.ask' => 'Ask on close (default)',
			'settingsModal.closeBehavior.askDescription' => 'Show a prompt when closing the window: minimize to tray or exit.',
			'settingsModal.closeBehavior.description' => 'Choose how Tsundoku behaves when the interface window is closed',
			'settingsModal.closeBehavior.exit' => 'Full exit',
			'settingsModal.closeBehavior.exitDescription' => 'Closing the window with the X stops the Tsundoku server completely.',
			'settingsModal.closeBehavior.savedToast' => 'Application settings saved',
			'settingsModal.closeBehavior.title' => 'Action on Window Close',
			'settingsModal.closeBehavior.tray' => 'Minimize to tray',
			'settingsModal.closeBehavior.trayDescription' => 'The server keeps running in the system tray.',
			'settingsModal.confirmMemory.clear' => 'Clear remembered decisions',
			'settingsModal.confirmMemory.clearedDesc' => 'All remembered decisions were cleared — confirmation dialogs will ask again.',
			'settingsModal.confirmMemory.clearedTitle' => 'Confirmations reset',
			'settingsModal.confirmMemory.hint' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} remembered decision. The button below clears it — confirmation dialogs will ask again.', other: '${count} remembered decisions. The button below clears them — confirmation dialogs will ask again.', zero: 'No remembered decisions yet: every confirmation asks again.', ), 
			'settingsModal.confirmMemory.title' => 'Remembered confirmations',
			'settingsModal.exitApp.button' => 'Stop Tsundoku (Exit)',
			'settingsModal.exitApp.closeClient' => 'Close Tsundoku',
			'settingsModal.exitApp.description' => 'Stops the Tsundoku server, closes the window, and removes the tray icon.',
			'settingsModal.exitApp.title' => 'Shut Down',
			'settingsModal.launchMode.appWindow' => 'App window',
			'settingsModal.launchMode.appWindowDescription' => 'Opens the interface in a separate native window without browser chrome (144 FPS).',
			'settingsModal.launchMode.browserTab' => 'Browser tab',
			'settingsModal.launchMode.browserTabDescription' => 'Opens the interface as a regular tab in your default browser.',
			'settingsModal.launchMode.description' => 'How Tsundoku opens its interface on launch and from the tray.',
			'settingsModal.launchMode.title' => 'Interface Launch Mode',
			'settingsModal.reading.bookPageMinutes' => 'Book reading speed',
			'settingsModal.reading.bookSpeedValidation' => 'Book reading speed must be between 0.2 and 10.0 min/page',
			'settingsModal.reading.description' => 'Personal reading speed settings used for estimated reading times and statistics.',
			'settingsModal.reading.mangaChapterMinutes' => 'Manga reading speed',
			'settingsModal.reading.mangaSpeedValidation' => 'Manga reading speed must be between 0.5 and 30.0 min/ch',
			'settingsModal.reading.saveButton' => 'Save',
			'settingsModal.reading.savedToast' => 'Reading speed settings saved successfully',
			'settingsModal.reading.title' => 'Reading Speed',
			'settingsModal.reading.bookPageMinutesCaption' => 'Default: 1.5 min/p. · Range: 0.2–10.0',
			'settingsModal.reading.bookPageMinutesUnit' => 'min/p.',
			'settingsModal.reading.mangaChapterMinutesCaption' => 'Default: 6.0 min/ch. · Range: 0.5–30.0',
			'settingsModal.reading.mangaChapterMinutesUnit' => 'min/ch.',
			'settingsModal.search.dragHint' => 'Drag to reorder',
			'settingsModal.search.fallback' => ({required num order}) => 'Backup (${order})',
			'settingsModal.search.moveDown' => 'Down',
			'settingsModal.search.moveUp' => 'Up',
			'settingsModal.search.navCategories.addBtn' => 'Add to navigation',
			'settingsModal.search.navCategories.cancel' => 'Cancel',
			'settingsModal.search.navCategories.customOpen' => 'Custom category',
			'settingsModal.search.navCategories.emptyText' => 'No promoted categories yet — add a preset or create your own.',
			'settingsModal.search.navCategories.hint' => 'Subcategories like \"Comics\" or \"Light Novels\" get their own navigation section and disappear from the parent category while active. Remove one — items return to the parent.',
			'settingsModal.search.navCategories.iconLabel' => 'Icon',
			'settingsModal.search.navCategories.kindFormat' => 'Edition format',
			'settingsModal.search.navCategories.kindGenre' => 'Genre',
			'settingsModal.search.navCategories.kindLabel' => 'Match by',
			'settingsModal.search.navCategories.kindTag' => 'Tag',
			'settingsModal.search.navCategories.parentLabel' => 'Parent category',
			'settingsModal.search.navCategories.removeBtn' => 'Remove from sidebar',
			'settingsModal.search.navCategories.savedToast' => 'Navigation categories updated',
			'settingsModal.search.navCategories.title' => 'Promoted sidebar categories',
			'settingsModal.search.navCategories.titleLabel' => 'Title',
			'settingsModal.search.navCategories.titleLabelPlaceholder' => 'e.g. Superheroes',
			'settingsModal.search.navCategories.valueHint' => 'For format — the exact value from the book card (comics, light_novel...); for genre/tag — the genre or tag name.',
			'settingsModal.search.navCategories.valueLabel' => 'Value',
			'settingsModal.search.navCategories.valuePlaceholder' => 'comics, light_novel, Comics...',
			'settingsModal.search.orderHint' => 'Configure the order of media type sections when searching All.',
			'settingsModal.search.orderTitle' => 'Category order in "All" search',
			'settingsModal.search.primary' => 'Primary',
			'settingsModal.search.prioritySaved' => 'Source priority saved',
			'settingsModal.search.saved' => 'Order saved',
			'settingsModal.search.sourcePriorityHint' => 'The order is saved even for disabled sources. Search skips disabled sources and tries the next one if there are no results.',
			'settingsModal.search.sourcePriorityTitle' => 'Source priority by media type',
			'settingsModal.search.kinopoisk' => 'Kinopoisk',
			'settingsModal.search.offlineDatabase' => 'Offline Database',
			'settingsModal.sources.providerDescriptions.anilist' => 'Catalog and ratings for anime and manga',
			'settingsModal.sources.providerDescriptions.imdb' => 'Film and television catalog',
			'settingsModal.sources.providerDescriptions.kinopoisk' => 'Russian and international releases and ratings',
			'settingsModal.sources.providerDescriptions.kitsu' => 'Community ratings for anime and manga',
			'settingsModal.sources.providerDescriptions.livelib' => 'Russian book catalog and reader ratings',
			'settingsModal.sources.providerDescriptions.mangadex' => 'Manga and manhwa chapters, volumes and ratings',
			'settingsModal.sources.providerDescriptions.mangalib' => 'Manga catalog and reader',
			'settingsModal.sources.providerDescriptions.mangaupdates' => 'Manga and manhwa catalog and ratings',
			_ => null,
		} ?? switch (path) {
			'settingsModal.sources.providerDescriptions.openlibrary' => 'Book catalog and reader ratings',
			'settingsModal.sources.providerDescriptions.rawg' => 'Video game catalog and ratings',
			'settingsModal.sources.providerDescriptions.shikimori' => 'Anime and manga catalog with community ratings',
			'settingsModal.sources.providerDescriptions.simkl' => 'Tracking and ratings for anime, films and TV series',
			'settingsModal.sources.providerDescriptions.sociallib' => 'Combined MangaLib, RanobeLib and AnimeLib catalogs',
			'settingsModal.sources.providerDescriptions.steam' => 'PC games and achievements. A Web API key adds the full achievement catalog and syncs unlocked achievements by SteamID64.',
			'settingsModal.sources.providerDescriptions.tmdb' => 'Film and television catalog and ratings',
			'settingsModal.sources.browserSession.active' => 'Session active',
			'settingsModal.sources.browserSession.activeFor' => ({required String source}) => '${source} session active:',
			'settingsModal.sources.browserSession.detected' => ({required String source}) => 'Picked up ${source} authorization from the browser',
			'settingsModal.sources.browserSession.detect' => 'Pick up the browser session',
			'settingsModal.sources.browserSession.fallbackHint' => ({required String site}) => 'Sign in to ${site} in your browser and try again',
			'settingsModal.sources.browserSession.manualInput' => 'Enter the token manually',
			'settingsModal.sources.browserSession.notFound' => ({required String source}) => 'No ${source} session found in browsers',
			'settingsModal.sources.browserSession.refresh' => 'Refresh the browser session',
			'settingsModal.sources.browserSession.simklClientId' => 'simkl.com client ID',
			'settingsModal.sources.browserSession.simklHint' => 'Sign in to simkl.com in your browser to pick up the session token automatically.',
			'settingsModal.sources.browserSession.socialLibHint' => 'Search does not require a key. Sign in to access the 18+ catalog and your bookmarks.',
			'settingsModal.sources.browserSession.socialLibToken' => 'Bearer token (accessToken from lib.social)',
			'settingsModal.sources.browserSession.socialLibTokenBadge' => 'Optional token (18+ / bookmarks)',
			'settingsModal.sources.currentKey' => 'Current key:',
			'settingsModal.sources.currentKeyColon' => 'Current key: ',
			'settingsModal.sources.description' => 'Metadata and rating providers supported by the application.',
			'settingsModal.sources.disable' => 'Disable',
			'settingsModal.sources.disabledBadge' => 'Disabled',
			'settingsModal.sources.enable' => 'Enable',
			'settingsModal.sources.enabledBadge' => 'Enabled',
			'settingsModal.sources.filterAll' => 'All types',
			'settingsModal.sources.filterLabel' => 'Filter by type',
			'settingsModal.sources.filterLabelColon' => 'Filter by type:',
			'settingsModal.sources.inputPlaceholder' => 'Enter API key...',
			'settingsModal.sources.keyConfigured' => 'API key configured (encrypted in SQLite)',
			'settingsModal.sources.keyMissing' => 'API key missing',
			'settingsModal.sources.keyRequired' => 'API key required',
			'settingsModal.sources.kindApi' => 'Official APIs',
			'settingsModal.sources.kindScrapers' => 'Site scrapers',
			'settingsModal.sources.noKeyRequired' => 'No API key needed',
			'settingsModal.sources.offline.activeBadge' => '✓ Active (0.3 ms)',
			'settingsModal.sources.offline.confirmDeleteBtn' => 'Delete',
			'settingsModal.sources.offline.dbDisableTitle' => 'Disable this database in search',
			'settingsModal.sources.offline.dbEnableTitle' => 'Enable this database in search',
			'settingsModal.sources.offline.deleteDumpBtn' => 'Delete source dump',
			'settingsModal.sources.offline.deleteDumpConfirm' => ({required String file}) => 'Delete the raw dump "${file}"? The .db database stays usable, but reindexing will require downloading the dump again.',
			'settingsModal.sources.offline.deleteDumpDone' => 'Source dump deleted',
			'settingsModal.sources.offline.deleteDumpTooltip' => 'Delete the raw source file (free up space) — the indexed database stays',
			'settingsModal.sources.offline.hint' => 'To connect your own databases or update data, place files into: data/offline/',
			'settingsModal.sources.offline.inactiveBadge' => 'Inactive',
			'settingsModal.sources.offline.offlineModeActive' => 'Active',
			'settingsModal.sources.offline.offlineModeDesc' => 'Disables any external network requests. Search and metadata operate exclusively from local SQLite databases',
			'settingsModal.sources.offline.offlineModeTitle' => 'Full Offline Autonomy Mode (Local Databases Only)',
			'settingsModal.sources.offline.pendingDumpsWarning' => ({required String files}) => 'Found raw dump files: ${files}. Click "Rescan" to build them into fast databases.',
			'settingsModal.sources.offline.reindexBtn' => 'Rescan dumps',
			'settingsModal.sources.offline.reindexToast' => 'Background offline dump reindexing started',
			'settingsModal.sources.offline.subtitle' => 'Instant offline search without internet or API rate limits',
			'settingsModal.sources.offline.testSearchBtn' => 'Test',
			'settingsModal.sources.offline.testSearchTooltip' => 'Test database search',
			'settingsModal.sources.offline.title' => 'Local Offline Databases (Layer 0)',
			'settingsModal.sources.offline.titleCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} title', other: '${count} titles', ), 
			'settingsModal.sources.optionalKey' => 'API key optional',
			'settingsModal.sources.optionalKeyHint' => 'API key is optional (search, covers & achievements work without it). Only needed for importing your library by SteamID',
			'settingsModal.sources.providersCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} source', other: '${count} sources', zero: '0 sources', ), 
			'settingsModal.sources.proxy.description' => 'Selective proxying of external sources: HTTP/HTTPS/SOCKS5. Local addresses are never proxied.',
			'settingsModal.sources.proxy.enabledLabel' => 'Proxy enabled',
			'settingsModal.sources.proxy.latency' => ({required num value}) => '${value} ms',
			'settingsModal.sources.proxy.needsUrlFirst' => 'Set and save the proxy URL first',
			'settingsModal.sources.proxy.passwordLabel' => 'Password (optional)',
			'settingsModal.sources.proxy.passwordPlaceholder' => 'Enter proxy password...',
			'settingsModal.sources.proxy.passwordStoredHint' => 'Password is stored (encrypted in SQLite). Type a new one to replace it.',
			'settingsModal.sources.proxy.perSourceHint' => 'This source\'s requests (API and covers) will go through the configured proxy',
			'settingsModal.sources.proxy.perSourceToggle' => 'Via proxy',
			'settingsModal.sources.proxy.perSourceToggleStatus' => ({required String source, required String status}) => '${source}: Via proxy ${status}',
			'settingsModal.sources.proxy.saveButton' => 'Save',
			'settingsModal.sources.proxy.savedToast' => 'Proxy settings saved — applied immediately, no restart',
			'settingsModal.sources.proxy.saving' => 'Saving...',
			'settingsModal.sources.proxy.testButton' => 'Test proxy',
			'settingsModal.sources.proxy.testFailed' => 'Proxy failed',
			'settingsModal.sources.proxy.testOk' => 'Proxy works',
			'settingsModal.sources.proxy.testing' => 'Testing...',
			'settingsModal.sources.proxy.title' => 'Network & Proxy',
			'settingsModal.sources.proxy.urlLabel' => 'Proxy URL',
			'settingsModal.sources.proxy.urlPlaceholder' => 'http://127.0.0.1:2080 or socks5://127.0.0.1:1080',
			'settingsModal.sources.proxy.usernameLabel' => 'Username (optional)',
			'settingsModal.sources.replaceKeyPlaceholder' => 'Replace API key...',
			'settingsModal.sources.saveError' => 'Failed to save API key',
			'settingsModal.sources.saveKey' => 'Save key',
			'settingsModal.sources.saved' => 'API key saved and encrypted successfully',
			'settingsModal.sources.savingKey' => 'Saving…',
			'settingsModal.sources.scraperBadge' => 'Web scraper (No API)',
			'settingsModal.sources.scraperEmptyText' => 'Site scrapers let you find and add titles from platforms with no public API (in the Mihon/Tachiyomi extension style). Once such sources ship, they will be listed here — each with its own toggle and a reachability check.',
			'settingsModal.sources.scraperEmptyTitle' => 'No site scrapers yet',
			'settingsModal.sources.sourceDisabledStatus' => ({required String source}) => '${source}: Disabled',
			'settingsModal.sources.sourceEnabledStatus' => ({required String source}) => '${source}: Enabled',
			'settingsModal.sources.testConnection' => 'Test connection',
			'settingsModal.sources.testFailed' => 'Connection failed',
			'settingsModal.sources.testSuccess' => ({required num ms}) => 'Connected (${ms} ms)',
			'settingsModal.sources.testing' => 'Testing...',
			'settingsModal.sources.title' => 'Supported Sources',
			'settingsModal.storage.coversPathLabel' => 'Covers:',
			'settingsModal.storage.customPathLabel' => 'Data path',
			'settingsModal.storage.customPathPlaceholder' => '/path/to/data',
			'settingsModal.storage.dbPathLabel' => 'Database:',
			'settingsModal.storage.description' => 'Choose where the app stores the database, covers, and logs. Changes take effect after restart.',
			'settingsModal.storage.franchiseDoneToast' => 'Library search complete',
			'settingsModal.storage.franchiseRescanButton' => 'Quick library search',
			'settingsModal.storage.franchiseRescanDescription' => 'Finds possible franchises using library data and saved relations.',
			'settingsModal.storage.franchiseRescanTitle' => 'Franchise suggestions',
			'settingsModal.storage.franchiseScanSummary' => ({required num scanned, required num suggestions}) => 'Scanned ${scanned} titles. New suggestions: ${suggestions}.',
			'settingsModal.storage.franchiseCountingTitle' => 'Franchise counting in statistics',
			'settingsModal.storage.franchiseCountingDescription' => 'Reading and watching totals always include all titles in the franchise.',
			'settingsModal.storage.franchiseCountAsOne' => 'Count as one',
			'settingsModal.storage.franchiseCountMembers' => 'Count each title separately',
			'settingsModal.storage.logsPathLabel' => 'Logs:',
			'settingsModal.storage.migrateLabel' => 'Migrate existing data to new location',
			'settingsModal.storage.modeCustom' => 'Custom path',
			'settingsModal.storage.modeDefault' => 'Default (system folder)',
			'settingsModal.storage.modePortable' => 'Near application (portable)',
			'settingsModal.storage.saveButton' => 'Save and Restart',
			'settingsModal.storage.savedToast' => 'Settings saved. The app will restart...',
			'settingsModal.storage.saving' => 'Saving...',
			'settingsModal.storage.searchCacheClearButton' => 'Clear search cache',
			'settingsModal.storage.searchCacheClearedToast' => 'Search query cache cleared',
			'settingsModal.storage.searchCacheConfirm' => 'Clear the search query cache? All stored answers will be removed and the next searches will go back to the external providers.',
			'settingsModal.storage.searchCacheDescription' => 'Successful answers from external search providers and their preview images are stored for 3 days (72 hours) in a separate cache (search_cache.db and search_cache_images/), so repeat queries don\'t burn API rate limits or hit captchas. The main database and the media library are untouched.',
			'settingsModal.storage.searchCacheStats' => ({required num entries, required num images, required String size}) => 'Entries: ${entries} · Images: ${images} · On disk: ${size}',
			'settingsModal.storage.searchCacheTitle' => 'Search Query Cache',
			'settingsModal.storage.title' => 'Data Storage',
			'settingsModal.storage.settingsFile' => 'Settings file (settings.jsonc)',
			'settingsModal.storage.storageConfigFile' => 'Storage config (storage.json)',
			'settingsModal.storage.clientLocalSettings' => 'Client local settings',
			'settingsModal.storage.maintenance' => 'Maintenance',
			'settingsModal.storage.pathCopied' => 'Path copied',
			'settingsModal.storage.copyPathHint' => 'Click to copy path',
			'settingsModal.storage.devSandboxNotice' => 'Dev Sandbox is active. Data, database, covers, and logs are stored in the project’s data-dev folder. Writes to the user’s system folder are disabled.',
			'settingsModal.storage.currentDataLocation' => 'Current data location:',
			'settingsModal.storage.nextDataLocation' => 'New location (data will move here after saving):',
			'settingsModal.storage.searchCacheSummary' => ({required int entries, required int images, required String size}) => '${entries} entries, ${images} images (${size})',
			'settingsModal.tabs.apiTokens' => 'API & Access',
			'settingsModal.tabs.appearance' => 'Appearance',
			'settingsModal.tabs.backup' => 'Backup',
			'settingsModal.tabs.desktop' => 'Application',
			'settingsModal.tabs.import' => 'Import',
			'settingsModal.tabs.reading' => 'Reading Speed',
			'settingsModal.tabs.search' => 'Search',
			'settingsModal.tabs.sources' => 'Sources',
			'settingsModal.tabs.storage' => 'Storage',
			'settingsModal.tabs.update' => 'Updates',
			'settingsModal.title' => 'Settings',
			'settingsModal.update.appliedToast' => 'Update applied, restarting server...',
			'settingsModal.update.assetSize' => ({required String size}) => 'Package size: ${size}',
			'settingsModal.update.changelogCompareCommits' => 'Compare commits on GitHub',
			'settingsModal.update.changelogCurrentVersionTitle' => ({required String version}) => 'What\'s new in current version (v${version})',
			'settingsModal.update.changelogFallbackHint' => 'GitHub release notes are empty — showing key highlights for the current version.',
			'settingsModal.update.changelogHistoryTitle' => 'Release history',
			'settingsModal.update.changelogNewVersionTitle' => ({required String version}) => 'What\'s new in ${version}',
			'settingsModal.update.changelogPublishedAt' => ({required String date}) => 'Published: ${date}',
			'settingsModal.update.changelogTitle' => 'Changelog',
			'settingsModal.update.checkButton' => 'Check for updates',
			'settingsModal.update.checking' => 'Checking for updates...',
			'settingsModal.update.currentVersion' => ({required String version}) => 'Version: ${version}',
			'settingsModal.update.installButton' => 'Download and install update',
			'settingsModal.update.installingStatus' => 'Downloading and installing update... The app will restart automatically',
			'settingsModal.update.loadFailed' => 'Failed to retrieve version information.',
			'settingsModal.update.openOnGithub' => 'Open on GitHub',
			'settingsModal.update.releaseNotesTitle' => 'Release notes',
			'settingsModal.update.restartedToast' => 'Server restarted successfully',
			'settingsModal.update.retryButton' => 'Retry',
			'settingsModal.update.stageDownloading' => 'Downloading update...',
			'settingsModal.update.stageExtracting' => 'Extracting files...',
			'settingsModal.update.stageRestarting' => 'Applying and restarting...',
			'settingsModal.update.unavailableReasons.container' => 'Auto-update is disabled inside a container — update the image manually',
			'settingsModal.update.unavailableReasons.fallback' => 'No compatible release archive found on GitHub for this OS — download manually',
			'settingsModal.update.unavailableReasons.noAssetLinux' => 'No Linux archive found in the GitHub release — download manually',
			'settingsModal.update.unavailableReasons.noAssetLinuxAppImage' => 'No Linux AppImage found in the GitHub release — download manually',
			'settingsModal.update.unavailableReasons.noAssetWindows' => 'No Windows archive found in the GitHub release — download manually',
			'settingsModal.update.unavailableReasons.readOnly' => 'Application directory is not writable — download the update manually',
			'settingsModal.update.unavailableReasons.signatureUnavailable' => 'Automatic installation requires a trusted release key and a signed archive',
			'settingsModal.update.unavailableReasons.unsupportedOs' => 'Auto-update is not supported on this OS — download manually',
			'settingsModal.update.upToDate' => 'You are running the latest version.',
			'settingsModal.update.updateAvailable' => ({required String current, required String latest}) => 'Update available: ${current} → ${latest}',
			'settingsModal.update.runningVersionDidNotChange' => 'The running version did not change.',
			'settingsModal.update.noReleaseNotes' => 'No release notes are available.',
			'settingsModal.update.preparingUpdate' => 'Preparing update…',
			'settingsModal.sections.general.title' => 'General',
			'settingsModal.sections.general.description' => 'Language, appearance, sidebar, and reading pace.',
			'settingsModal.sections.sources.title' => 'Sources and search',
			'settingsModal.sections.sources.description' => 'Where the app gets its data and the order it searches in.',
			'settingsModal.sections.data.title' => 'Library and data',
			'settingsModal.sections.data.description' => 'Where your library lives and how to move, back up, or clear it.',
			'settingsModal.sections.access.title' => 'Servers and access',
			'settingsModal.sections.access.description' => 'Which server the app connects to and who can access it remotely.',
			'settingsModal.sections.app.title' => 'Application',
			'settingsModal.sections.app.description' => 'Window behavior, confirmations, and updates.',
			'settingsModal.sections.providers' => 'Providers',
			'settingsModal.sections.priorityAndOrder' => 'Priority and order',
			'settingsModal.sections.networkAndOfflineDatabases' => 'Network and offline databases',
			'settingsModal.sections.backupsAndExport' => 'Backups and export',
			'settingsModal.sections.searchHint' => 'Search settings',
			'settingsModal.sections.noSettingsFound' => 'No settings found',
			'settingsModal.sections.clearSearch' => 'Clear search',
			'settingsModal.sections.applicationGroup' => 'Application',
			'settingsModal.sections.contentGroup' => 'Content',
			'settingsModal.sections.systemGroup' => 'System',
			'settingsModal.sections.appearanceSearchTerms' => 'brightness theme palette accent contrast surfaces colors density motion artwork dark light graphite custom hex deep black catppuccin raspberry fjord sand evergreen monochrome language icon sidebar subcategories blur blurred blurring hide covers',
			'settingsModal.sections.sourcesSearchTerms' => 'sources API keys web scrapers',
			'settingsModal.sections.searchSearchTerms' => 'categories search order sources aliases commands',
			'settingsModal.sections.networkSearchTerms' => 'proxy offline mode databases',
			'settingsModal.sections.storageSearchTerms' => 'storage location folder cache franchises maintenance statistics counting count as one count each title separately quick library search',
			'settingsModal.sections.backupSearchTerms' => 'backup restore reset library settings JSON CSV',
			'settingsModal.sections.apiTokensSearchTerms' => 'servers connections token authorization',
			'settingsModal.sections.desktopSearchTerms' => 'window tray quit confirmations',
			'settingsModal.sections.updateSearchTerms' => 'version install updates',
			'settingsModal.sections.readingSearchTerms' => 'speed books manga reading',
			'shellFlow.storageCheckFailed' => 'Couldn’t check where this server stores your library.',
			'smartFlow.loading' => 'Checking matches…',
			'smartFlow.invalid' => 'Check the rule values and ranges.',
			'smartFlow.unreadable' => 'Saved rules could not be read. Choose new rules before saving.',
			'smartFlow.unavailable' => 'Preview unavailable',
			'sort.created' => 'Date added',
			'sort.label' => 'Sort',
			'sort.newest' => 'Newest first',
			'sort.oldest' => 'Oldest first',
			'sort.rating' => 'Top rated',
			'sort.title' => 'Alphabetical',
			'sort.updated' => 'Recently active',
			'sort.priorityTitle' => 'Sort priority',
			'sort.titlesTab' => 'Titles',
			'sort.statusGroupsOrder' => 'Status group order',
			'sort.reset' => 'Reset',
			'sort.descending' => 'Descending',
			'sort.ascending' => 'Ascending',
			'sort.criteria.completedAt' => 'Completion date',
			'sort.criteria.title' => 'Title',
			'sort.criteria.userRating' => 'My rating',
			'sort.criteria.releaseYear' => 'Release year',
			'sort.criteria.createdAt' => 'Date added',
			'sort.criteria.progress' => 'Progress',
			'sort.shortCriteria.completedAt' => 'Completion date',
			'sort.shortCriteria.title' => 'Title',
			'sort.shortCriteria.userRating' => 'Rating',
			'sort.shortCriteria.releaseYear' => 'Year',
			'sort.shortCriteria.createdAt' => 'Added',
			'sort.shortCriteria.progress' => 'Progress',
			'staleTriage.actionDrop' => 'Drop',
			'staleTriage.actionFocus' => 'Focus',
			'staleTriage.actionOnHold' => 'Pause',
			'staleTriage.actionToPlanned' => 'To Planned',
			'staleTriage.daysInactive' => ({required num days, required String date}) => '⏱ Inactive: ${days} d (since ${date})',
			'staleTriage.foundCount' => ({required num count}) => 'Stale items found: ${count}',
			'staleTriage.staleBadge' => 'inactive >180 d',
			'staleTriage.staleCountBadge' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} inactive >180 d', other: '${count} inactive >180 d', ), 
			'staleTriage.staleTriageSubtitle' => 'In-progress titles you haven\'t returned to in a while. Declutter your list in 1 click.',
			'staleTriage.staleTriageTitle' => 'Stale Backlog Triage',
			'staleTriage.threshold180' => '180 days (6 mo)',
			'staleTriage.threshold365' => '1 year (365 d)',
			'staleTriage.threshold90' => '90 days (3 mo)',
			'staleTriage.toastDropped' => 'Marked as dropped',
			'staleTriage.toastFocus' => 'Returned to focus',
			'staleTriage.toastOnHold' => 'Paused',
			'staleTriage.toastPlanned' => 'Moved to planned',
			'staleTriage.triageActionLink' => 'Review abandoned titles →',
			'staleTriage.triageCompleteText' => ({required num threshold}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(threshold, one: 'There are no abandoned titles older than ${threshold} day in your backlog. Attention is free for current stories.', other: 'There are no abandoned titles older than ${threshold} days in your backlog. Attention is free for current stories.', ), 
			'staleTriage.triageCompleteTitle' => 'Great job!',
			'stats.achievements' => 'Library achievements',
			'stats.activityStreak' => 'Activity streak',
			'stats.anime' => 'Anime',
			'stats.averageByCategory' => 'Average rating by category',
			'stats.averagePrefix' => 'Average',
			'stats.averageScore' => 'Average rating',
			'stats.averageScoreChip' => ({required num score}) => 'Average: ${score} ★',
			'stats.backlogTitle' => 'Library balance (Tsundoku Index)',
			'stats.badges.bibliophile.description' => 'Read 1,000+ pages or chapters',
			'stats.badges.bibliophile.title' => 'Bibliophile',
			'stats.badges.hundredClub.description' => 'Complete 100 titles',
			'stats.badges.hundredClub.title' => 'Century Club',
			'stats.badges.omnivore.description' => 'Be active in at least 4 media formats',
			'stats.badges.omnivore.title' => 'Cultural Omnivore',
			'stats.badges.perfectionist.description' => 'Give a 10-star rating to at least 3 titles',
			'stats.badges.perfectionist.title' => 'Perfectionist',
			'stats.badges.streakMaster.description' => 'Maintain an activity streak of 7 days',
			'stats.badges.streakMaster.title' => 'Streak Master',
			'stats.badges.timeKeeper.description' => 'Spend 100+ hours with media',
			'stats.badges.timeKeeper.title' => 'Time Keeper',
			'stats.balancedVerdict' => '🟡 A healthy cultural balance. Your collection keeps growing and getting explored.',
			'stats.books' => 'Books',
			'stats.booksCompleted' => 'Books read',
			'stats.chapters' => 'Chapters read',
			'stats.chaptersFormattedValue' => ({required String count}) => '${count} ch.',
			'stats.chaptersShort' => 'ch.',
			'stats.completed' => 'Completed',
			'stats.completedInYear' => ({required num count}) => '${count} this year',
			'stats.completedItems' => 'Completed',
			'stats.completedOnDateTooltip' => ({required String date, required String completedText}) => '${date}: ${completedText}',
			'stats.completedTooltip' => ({required num count}) => '${count} completed',
			'stats.emptyVerdict' => 'Your library is empty. Add your first titles!',
			'stats.episodes' => 'Episodes watched',
			'stats.episodesFormattedValue' => ({required String count}) => '${count} ep.',
			'stats.episodesShort' => 'ep.',
			'stats.games' => 'Games',
			'stats.gamesCompleted' => 'Games completed',
			'stats.genreCategories.all' => 'All',
			'stats.genreCategories.anime' => 'Anime',
			'stats.genreCategories.book' => 'Books',
			'stats.genreCategories.game' => 'Games',
			'stats.genreCategories.manga' => 'Manga',
			'stats.genreCategories.movie' => 'Movies',
			'stats.genreCategories.series' => 'TV shows',
			'stats.heatmapTitle' => 'Activity over the past year',
			'stats.heatmapTooltip' => ({required num count, required String date}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${date}: ${count} action', other: '${date}: ${count} actions', zero: '${date}: 0 actions', ), 
			'stats.heatmapTotal' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} action this year', other: '${count} actions this year', zero: '0 actions this year', ), 
			'stats.heroSubtitle' => ({required String days}) => '${days} days of stories, worlds, and adventures.',
			'stats.heroTitle' => ({required String hours, required String titles}) => 'You spent ${hours} hours across ${titles} titles.',
			'stats.hours' => 'Hours played',
			'stats.hoursFormattedValue' => ({required String hours}) => '${hours} h',
			'stats.hoursShort' => 'h',
			'stats.hoursValue' => ({required num hours}) => '${hours} h',
			'stats.inProgress' => 'In progress',
			'stats.inProgressItems' => 'In progress',
			'stats.less' => 'Less',
			'stats.manga' => 'Manga',
			'stats.monthlyActivity' => 'Activity over 12 months',
			'stats.months.apr' => 'Apr',
			'stats.months.aug' => 'Aug',
			'stats.months.dec' => 'Dec',
			'stats.months.feb' => 'Feb',
			'stats.months.jan' => 'Jan',
			'stats.months.jul' => 'Jul',
			'stats.months.jun' => 'Jun',
			'stats.months.mar' => 'Mar',
			'stats.months.may' => 'May',
			'stats.months.nov' => 'Nov',
			'stats.months.oct' => 'Oct',
			'stats.months.sep' => 'Sep',
			'stats.more' => 'More',
			'stats.movies' => 'Movies',
			'stats.moviesCompleted' => 'Movies watched',
			'stats.pages' => 'Pages read',
			'stats.pagesFormattedValue' => ({required String count}) => '${count} pp.',
			'stats.pagesShort' => 'pp.',
			'stats.planned' => 'Planned',
			'stats.plannedItems' => 'Planned',
			'stats.productiveVerdict' => '🟢 Highly productive! You finish more than half of what you start. Your backlog is under control.',
			'stats.progress' => 'Progress',
			'stats.ratingDistribution' => 'Rating distribution',
			'stats.ratingPsychology' => 'Rating breakdown',
			'stats.scopeAll' => 'All with progress',
			'stats.scopeCompleted' => 'Completed only',
			'stats.segmentTooltip' => ({required String label, required num count, required num percent}) => '${label}: ${count} (${percent}%)',
			'stats.series' => 'TV shows',
			'stats.streakDays' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} active day in a row', other: '${count} active days in a row', zero: '0 active days in a row', ), 
			'stats.tabSummary' => 'Summary',
			'stats.tabTaste' => 'Taste profile',
			'stats.taste.comparisonDivider' => 'vs',
			'stats.taste.disappointment' => 'The big letdown',
			'stats.taste.disappointmentHint' => 'The world loved it, you didn\'t',
			'stats.taste.divergenceBadge' => 'Gap',
			'stats.taste.divergenceEmpty' => 'No titles with both your score and a world rating yet.',
			'stats.taste.divergenceTitle' => 'Me against the world',
			'stats.taste.dropAnalytics.averageProgress' => ({required String value}) => 'avg ${value}%',
			'stats.taste.dropAnalytics.avgDropText' => ({required num avg}) => 'On average, you drop titles at ${avg}% of progress',
			'stats.taste.dropAnalytics.earlyDrop' => 'Early drop (<20%)',
			'stats.taste.dropAnalytics.earlyDropStat' => ({required int count, required int percent}) => 'Early drop (<20%): ${count} (${percent}%)',
			'stats.taste.dropAnalytics.empty' => 'No dropped titles yet — everything started is finished or on hold.',
			'stats.taste.dropAnalytics.insight' => 'Most drops happen early, before 20% progress.',
			'stats.taste.dropAnalytics.lateDrop' => 'Near the end (>70%)',
			'stats.taste.dropAnalytics.lateDropStat' => ({required int count, required int percent}) => 'Near the end (>70%): ${count} (${percent}%)',
			'stats.taste.dropAnalytics.midDrop' => 'Midway (20–70%)',
			'stats.taste.dropAnalytics.midDropStat' => ({required int count, required int percent}) => 'Midway (20–70%): ${count} (${percent}%)',
			'stats.taste.dropAnalytics.noReturnTitle' => 'Point of No Return',
			'stats.taste.dropAnalytics.title' => 'Drop Analysis',
			'stats.taste.dropAnalytics.topReasonsTitle' => 'Top drop reasons',
			'stats.taste.dropAnalytics.totalDropped' => ({required num count}) => 'Total dropped: ${count}',
			'stats.taste.emptyData' => 'Not enough data yet — add and rate titles to reveal your taste profile.',
			'stats.taste.eraHint' => 'Decades of your favorite titles (rated 8+ or completed)',
			'stats.taste.eraTitle' => 'Golden era',
			'stats.taste.eras.1980s' => '1980s',
			'stats.taste.eras.1990s' => '1990s',
			'stats.taste.eras.2000s' => '2000s',
			'stats.taste.eras.2010s' => '2010s',
			'stats.taste.eras.2020s' => '2020s',
			'stats.taste.eras.pre-1980' => 'Before 1980',
			'stats.taste.hiddenGem' => 'My hidden gem',
			'stats.taste.hiddenGemHint' => 'Your score towers over the world\'s',
			'stats.taste.paradoxCompletion' => 'Completion',
			'stats.taste.paradoxDrop' => 'Dropped',
			'stats.taste.paradoxTitle' => 'Genre paradox',
			'stats.taste.personaBadge' => 'Taste archetype',
			'stats.taste.personas.action_junkie.description' => 'Action, shounen, and thriller titles make up the core of your library.',
			'stats.taste.personas.action_junkie.title' => 'Action Junkie',
			'stats.taste.personas.action_junkie.traits.0' => 'High tempo',
			'stats.taste.personas.action_junkie.traits.1' => 'Kinetic spectacle',
			'stats.taste.personas.action_junkie.traits.2' => 'Fighting spirit',
			'stats.taste.personas.archivist.description' => 'Your collection is balanced without leaning heavily toward a single genre or format.',
			'stats.taste.personas.archivist.title' => 'Thoughtful Archivist',
			'stats.taste.personas.archivist.traits.0' => 'Mindful pace',
			'stats.taste.personas.archivist.traits.1' => 'Depth over speed',
			'stats.taste.personas.archivist.traits.2' => 'Intentional curation',
			'stats.taste.personas.bookworm.description' => 'Books account for the largest share of your time and completed titles.',
			'stats.taste.personas.bookworm.title' => 'Literary Bookworm',
			'stats.taste.personas.bookworm.traits.0' => 'Power of prose',
			'stats.taste.personas.bookworm.traits.1' => 'Mindful reading',
			'stats.taste.personas.bookworm.traits.2' => 'Rich imagination',
			'stats.taste.personas.cinephile.description' => 'Feature films make up the largest share of your watch time.',
			'stats.taste.personas.cinephile.title' => 'Cinephile Connoisseur',
			'stats.taste.personas.cinephile.traits.0' => 'Visual language',
			'stats.taste.personas.cinephile.traits.1' => 'Auteur cinema',
			'stats.taste.personas.cinephile.traits.2' => 'Directorial style',
			'stats.taste.personas.cozy_hedonist.description' => 'Slice of life, comedy, and romance are your most frequent genres.',
			'stats.taste.personas.cozy_hedonist.title' => 'Cozy Hedonist',
			'stats.taste.personas.cozy_hedonist.traits.0' => 'Cozy vibes',
			'stats.taste.personas.cozy_hedonist.traits.1' => 'Warmhearted tales',
			'stats.taste.personas.cozy_hedonist.traits.2' => 'Stress-free comfort',
			'stats.taste.personas.critic.description' => 'Your scores are stricter than average, with top marks reserved for a few titles.',
			'stats.taste.personas.critic.title' => 'Strict Critic',
			'stats.taste.personas.critic.traits.0' => 'High standards',
			'stats.taste.personas.critic.traits.1' => 'Honest reviews',
			'stats.taste.personas.critic.traits.2' => 'Uncompromising taste',
			'stats.taste.personas.dark_philosopher.description' => 'Psychological, philosophical, and dark stories dominate your library.',
			'stats.taste.personas.dark_philosopher.title' => 'Seinen Philosopher',
			'stats.taste.personas.dark_philosopher.traits.0' => 'Grim realism',
			'stats.taste.personas.dark_philosopher.traits.1' => 'Psychological depth',
			'stats.taste.personas.dark_philosopher.traits.2' => 'Philosophical nuance',
			'stats.taste.personas.enthusiast.description' => 'You give high scores to most of the titles you finish.',
			'stats.taste.personas.enthusiast.title' => 'Generous Enthusiast',
			'stats.taste.personas.enthusiast.traits.0' => 'Pure enthusiasm',
			'stats.taste.personas.enthusiast.traits.1' => 'Generous marks',
			'stats.taste.personas.enthusiast.traits.2' => 'Open heart',
			'stats.taste.personas.gamer.description' => 'Video games take up the largest share of your tracked time.',
			'stats.taste.personas.gamer.title' => 'Hardcore Gamer',
			'stats.taste.personas.gamer.traits.0' => 'Deep immersion',
			'stats.taste.personas.gamer.traits.1' => 'Mechanics master',
			'stats.taste.personas.gamer.traits.2' => 'Interactive focus',
			'stats.taste.personas.manga_reader.description' => 'Manga and manhwa make up the core focus of your library.',
			'stats.taste.personas.manga_reader.title' => 'Manga Digger',
			'stats.taste.personas.manga_reader.traits.0' => 'Chapter hunter',
			'stats.taste.personas.manga_reader.traits.1' => 'Manhwa connoisseur',
			'stats.taste.personas.manga_reader.traits.2' => 'Visual pacing',
			'stats.taste.personas.omnivore.description' => 'You split your time evenly across games, movies, series, books, and manga.',
			'stats.taste.personas.omnivore.title' => 'Cultural Omnivore',
			'stats.taste.personas.omnivore.traits.0' => 'All formats',
			'stats.taste.personas.omnivore.traits.1' => 'No genre limits',
			'stats.taste.personas.omnivore.traits.2' => 'Eclectic appetite',
			'stats.taste.personas.otaku.description' => 'Anime makes up a significant share of your watch time.',
			'stats.taste.personas.otaku.title' => 'Anime Cinephile',
			'stats.taste.personas.otaku.traits.0' => 'Anime focus',
			'stats.taste.personas.otaku.traits.1' => 'Studio connoisseur',
			'stats.taste.personas.otaku.traits.2' => 'Sakuga lover',
			'stats.taste.personas.perfectionist.description' => 'You finish the vast majority of the titles you start.',
			'stats.taste.personas.perfectionist.title' => 'Perfectionist Completer',
			'stats.taste.personas.perfectionist.traits.0' => 'Finisher',
			'stats.taste.personas.perfectionist.traits.1' => 'Never DNFs',
			'stats.taste.personas.perfectionist.traits.2' => 'Iron focus',
			'stats.taste.personas.serial_binger.description' => 'TV series and multi-season stories account for most of your watch time.',
			'stats.taste.personas.serial_binger.title' => 'Serial Binger',
			'stats.taste.personas.serial_binger.traits.0' => 'Season binger',
			'stats.taste.personas.serial_binger.traits.1' => 'Complex plotlines',
			'stats.taste.personas.serial_binger.traits.2' => 'Serial enthusiast',
			'stats.taste.personas.tsundoku_master.description' => 'Your planned backlog is substantially larger than your completed list.',
			'stats.taste.personas.tsundoku_master.title' => 'Tsundoku Master',
			'stats.taste.personas.tsundoku_master.traits.0' => 'Infinite backlog',
			'stats.taste.personas.tsundoku_master.traits.1' => 'Treasure hunter',
			'stats.taste.personas.tsundoku_master.traits.2' => 'Dreamer',
			'stats.taste.personas.visionary.description' => 'Sci-fi and cyberpunk lead the genres in your collection.',
			'stats.taste.personas.visionary.title' => 'Futurist Visionary',
			'stats.taste.personas.visionary.traits.0' => 'Future genres',
			'stats.taste.personas.visionary.traits.1' => 'Tech and space',
			'stats.taste.personas.visionary.traits.2' => 'Expansive horizons',
			'stats.taste.radarHint' => 'Area — the genre\'s share of your library, ★ — your average score',
			'stats.taste.radarTitle' => 'Taste radar',
			'stats.taste.scoreComparisonHeader' => 'Your score · World rating',
			'stats.taste.sunkCostAdvice' => 'Includes dropped titles and scores of 5 or lower.',
			'stats.taste.sunkCostCategoryHours' => ({required String category, required num hours}) => '${category}: ${hours} h',
			'stats.taste.sunkCostMessage' => ({required String hours, required String percent}) => '${hours} h (${percent}% of your total time) went to titles you didn\'t enjoy or dropped',
			'stats.taste.sunkCostOther' => 'Other',
			'stats.taste.sunkCostTitle' => 'Lost time syndrome',
			'stats.taste.sunkCostTitlesCount' => ({required num count}) => 'titles in the red zone: ${count}',
			'stats.taste.traits.all_formats' => 'All formats',
			'stats.taste.traits.anime_focus' => 'Anime focus',
			'stats.taste.traits.auteur_cinema' => 'Auteur cinema',
			'stats.taste.traits.chapter_hunter' => 'Chapter hunter',
			'stats.taste.traits.complex_plotlines' => 'Complex plotlines',
			'stats.taste.traits.cozy_vibes' => 'Cozy vibes',
			'stats.taste.traits.deep_immersion' => 'Deep immersion',
			'stats.taste.traits.depth_over_speed' => 'Depth over speed',
			'stats.taste.traits.directorial_style' => 'Directorial style',
			'stats.taste.traits.dreamer' => 'Dreamer',
			'stats.taste.traits.eclectic_appetite' => 'Eclectic appetite',
			'stats.taste.traits.expansive_horizons' => 'Expansive horizons',
			'stats.taste.traits.fighting_spirit' => 'Fighting spirit',
			'stats.taste.traits.finisher' => 'Finisher',
			'stats.taste.traits.future_genres' => 'Genres of the future',
			'stats.taste.traits.generous_marks' => 'Generous marks',
			'stats.taste.traits.grim_realism' => 'Grim realism',
			'stats.taste.traits.high_standards' => 'High standards',
			'stats.taste.traits.high_tempo' => 'High tempo',
			'stats.taste.traits.honest_reviews' => 'Honest reviews',
			'stats.taste.traits.infinite_backlog' => 'Infinite backlog',
			'stats.taste.traits.intentional_curation' => 'Intentional curation',
			'stats.taste.traits.interactive_focus' => 'Interactive focus',
			'stats.taste.traits.iron_focus' => 'Iron focus',
			'stats.taste.traits.kinetic_spectacle' => 'Kinetic spectacle',
			'stats.taste.traits.manhwa_connoisseur' => 'Manhwa connoisseur',
			'stats.taste.traits.mechanics_master' => 'Mechanics master',
			'stats.taste.traits.mindful_pace' => 'Mindful pace',
			'stats.taste.traits.mindful_reading' => 'Mindful reading',
			'stats.taste.traits.no_dnf' => 'Never DNFs',
			'stats.taste.traits.no_genre_limits' => 'No genre limits',
			'stats.taste.traits.open_heart' => 'Open heart',
			'stats.taste.traits.philosophical_nuance' => 'Philosophical nuance',
			'stats.taste.traits.power_of_prose' => 'Power of prose',
			'stats.taste.traits.psychological_depth' => 'Psychological depth',
			'stats.taste.traits.pure_enthusiasm' => 'Pure enthusiasm',
			'stats.taste.traits.rich_imagination' => 'Rich imagination',
			_ => null,
		} ?? switch (path) {
			'stats.taste.traits.sakuga_lover' => 'Sakuga lover',
			'stats.taste.traits.season_binger' => 'Season binger',
			'stats.taste.traits.serial_enthusiast' => 'Serial enthusiast',
			'stats.taste.traits.stress_free_comfort' => 'Stress-free comfort',
			'stats.taste.traits.studio_connoisseur' => 'Studio connoisseur',
			'stats.taste.traits.tech_and_space' => 'Tech and space',
			'stats.taste.traits.treasure_hunter' => 'Treasure hunter',
			'stats.taste.traits.uncompromising_taste' => 'Uncompromising taste',
			'stats.taste.traits.visual_language' => 'Visual language',
			'stats.taste.traits.visual_pacing' => 'Visual pacing',
			'stats.taste.traits.warmhearted_tales' => 'Warmhearted tales',
			'stats.taste.worldScore' => 'World rating',
			'stats.taste.yourScore' => 'Your score',
			'stats.title' => 'Statistics',
			'stats.topGenres' => 'Top genres',
			'stats.totalItems' => 'Titles in library',
			'stats.totalTime' => 'Total time',
			'stats.tsundokuVerdict' => 'The spirit of Tsundoku! Your planned stack is full of future discoveries. Pick a title for tonight.',
			'stats.unlocked' => 'UNLOCKED ✓',
			'stats.unlockedCount' => ({required num count, required num percent}) => '${count} of 6 unlocked (${percent}%)',
			'stats.dropInsightEarly' => 'Most drops happen early, before 20% progress.',
			'stats.dropInsightLate' => 'A large share of drops occur late, after 70% progress.',
			'stats.dropInsightEven' => 'Drops are spread evenly across progress stages.',
			'stats.noGenresInCategory' => 'No genre data for this category',
			'statsFlow.unmeasurableDrops' => ({required num count}) => 'Titles without a progress estimate — ${count}',
			'status.all' => 'All',
			'status.completed' => 'Completed',
			'status.dropped' => 'Dropped',
			'status.inProgress' => 'In progress',
			'status.label' => 'Status',
			'status.paused' => 'On hold',
			'status.planned' => 'Planned',
			'timeBudget.applyCustomTime' => 'Apply',
			'timeBudget.customTimePlaceholder' => 'Time…',
			'timeBudget.emptyHint' => ({required String timeLabel}) => 'Nothing in your backlog fits in ${timeLabel}. Try choosing a longer time slot or adding shorter titles.',
			'timeBudget.emptyTitle' => 'Nothing fits this time slot',
			'timeBudget.filterTitle' => 'Available time',
			'timeBudget.options.all' => 'All',
			'timeBudget.options.h1' => '1 h',
			'timeBudget.options.h1_5' => '1.5 h',
			'timeBudget.options.h2_plus' => '2 h+',
			'timeBudget.options.m15' => '15 m',
			'timeBudget.options.m30' => '30 m',
			'timeBudget.options.m45' => '45 m',
			'timeBudget.reset' => 'Reset',
			'timeBudget.summary' => ({required num finishable, required num fitting}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(finishable, one: 'Matching titles: ${fitting} • 🔥 Can finish: ${finishable}', other: 'Matching titles: ${fitting} • 🔥 Can finish: ${finishable}', zero: 'Matching titles: ${fitting}', ), 
			'timeBudget.unitHours' => 'h',
			'timeBudget.unitMin' => 'min',
			'timeBudget.chipMinutes' => ({required int minutes}) => '${minutes}m',
			'timeBudget.chipHours' => ({required String hours}) => '${hours}h',
			'timeBudget.chipHoursMinutes' => ({required int hours, required int minutes}) => '${hours}h ${minutes}m',
			'timeBudget.movieEntire' => ({required int minutes}) => '🔥 Entire: ${minutes} min',
			'timeBudget.episodesFinish' => ({required int count, required int minutes}) => '🔥 Finish: ${count} ep. (~${minutes} min)',
			'timeBudget.episodesSession' => ({required int count, required int minutes}) => 'Watch: ${count} ep. (~${minutes} min)',
			'timeBudget.oneEpisode' => ({required int minutes}) => '1 ep. (~${minutes} min)',
			'timeBudget.pagesFinish' => ({required int count, required int minutes}) => '🔥 Finish: ${count} pp. (~${minutes} min)',
			'timeBudget.pagesSession' => ({required int count}) => 'In session: ~${count} pp.',
			'timeBudget.chaptersFinish' => ({required int count, required int minutes}) => '🔥 Finish: ${count} ch. (~${minutes} min)',
			'timeBudget.chaptersSession' => ({required int count}) => 'You can read: ~${count} ch.',
			'timeBudget.oneChapter' => ({required int minutes}) => '~1 ch. (~${minutes} min)',
			'timeBudget.gameSession' => ({required int minutes}) => 'Gaming session: ${minutes} min',
			'toast.actionFailed' => 'The action failed',
			'toast.close' => 'Close',
			'toast.collapse' => 'Collapse',
			'toast.descActionDone' => 'The action completed successfully.',
			'toast.descAuth' => 'The auth token is stored; requests to the source now run under your account.',
			'toast.descAuthOff' => 'The account link was removed; the source stays available without auth.',
			'toast.descCopied' => 'The value was copied to the clipboard.',
			'toast.descCreated' => 'The new item was added to the library and is ready to use.',
			'toast.descDeleted' => 'The item was removed from the library permanently.',
			'toast.descNoItems' => 'Add at least one title to the library to get a recommendation.',
			'toast.descOpened' => 'The file was opened in the default system application.',
			'toast.descResolved' => 'The choice was applied: the duplicate was handled as decided.',
			'toast.descRetry' => 'Check the server connection and try again.',
			'toast.descRevealed' => 'The file folder was revealed in the file manager.',
			'toast.descSaved' => 'The changes are saved in the library and will survive a page reload.',
			'toast.descUpdated' => 'The data was updated in the library.',
			'toast.descValidation' => 'Check the entered values and fix the highlighted fields.',
			'toast.expand' => 'Expand',
			'toast.keepStatus' => 'Keep status',
			'toast.ok' => 'OK',
			'toast.statusAutoChangedDesc' => ({required String title}) => 'Progress for “${title}” moved from 0 to 1, so the status was automatically set to “In progress”.',
			'toast.statusAutoChangedTitle' => 'Status changed to “In progress”',
			'toast.undo' => 'Undo',
			'types.book' => 'Book',
			'types.game' => 'Game',
			'types.manga' => 'Manga',
			'types.movie' => 'Movie',
			'types.tvshow' => 'TV Show',
			'views.smartMembershipHint' => 'Smart lists are filled automatically by their rules.',
			'views.allDays' => 'All days',
			'views.backlogSubtitle' => 'Beat the Release',
			'views.backlogTitle' => 'Backlog Deadlines',
			'views.calendarAllDays' => 'All days',
			'views.calendarBacklogPaceEveryDays' => ({required num days, required String unit}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(days, one: 'Pace: 1 ${unit} every ${days} day', other: 'Pace: 1 ${unit} every ${days} days', ), 
			'views.calendarBacklogPacePerDay' => ({required String rate, required String unit}) => 'Pace: ~${rate} ${unit}/day',
			'views.calendarCategoryLabel' => 'Category',
			'views.calendarCellModeIcons' => 'Icons',
			'views.calendarCellModePosters' => 'Covers',
			'views.calendarCheckNow' => 'Check',
			'views.calendarCheckUpdatesTooltip' => 'Check for updates',
			'views.calendarChecking' => 'Checking...',
			'views.calendarCurrentMonth' => 'Current month',
			'views.calendarEmptyHint' => 'Dates of automatic checks for your ongoing titles and episode schedules will appear here',
			'views.calendarEmptyTitle' => 'No scheduled events this month',
			'views.calendarEventKindLabel' => 'Event type',
			'views.calendarEventsCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '1 event', other: '${count} events', zero: '0 events', ), 
			'views.calendarExportIcs' => 'Export .ICS',
			'views.calendarExportIcsTitle' => 'Download the calendar as iCalendar (Apple Calendar, Google Calendar, Thunderbird)',
			'views.calendarFilterAirDate' => 'Episodes',
			'views.calendarFilterAll' => 'All Events',
			'views.calendarFilterAllCategories' => 'All categories',
			'views.calendarFilterAllEvents' => 'All events',
			'views.calendarFilterAutoRefresh' => 'Auto-checks',
			'views.calendarFilterNoAutoRefresh' => 'Hide auto-checks (releases & episodes only)',
			'views.calendarFilterOnlyAirDate' => 'Episodes only',
			'views.calendarFilterOnlyAutoRefresh' => 'Auto-checks only',
			'views.calendarFilterOnlyRelease' => 'Releases only',
			'views.calendarFilterRelease' => 'Releases',
			'views.calendarKindCheck' => 'Check',
			'views.calendarKindEpisode' => 'Episode',
			'views.calendarKindEvent' => 'Event',
			'views.calendarMoreEvents' => ({required num count}) => '+${count} more',
			'views.calendarNextMonth' => 'Next month',
			'views.calendarNoEvents' => 'No events',
			'views.calendarNoEventsOnDate' => 'No scheduled events on this date',
			'views.calendarPrevMonth' => 'Previous month',
			'views.calendarReset' => 'Reset',
			'views.calendarSelectDay' => 'Select a day in the calendar',
			'views.calendarSubtitle' => 'Schedule of upcoming episodes, premieres and automatic chapter checks',
			'views.calendarTitle' => 'Release & Update Calendar',
			'views.calendarToday' => 'Today',
			'views.calendarTomorrow' => 'Tomorrow',
			'views.calendarViewFeed' => 'Upcoming Feed',
			'views.calendarViewMonth' => 'Month View',
			'views.clearHistory' => 'Clear history',
			'views.confirmClearHistory' => 'Delete activity events and current tracking dates? Dates from previous attempts will be kept.',
			'views.confirmDeleteHistoryEntry' => 'Delete this history entry?',
			'views.emptyChronicleHint' => 'Mark titles as completed — they will appear here by year.',
			'views.emptyChronicleTitle' => 'Chronicle is empty',
			'views.filterByDate' => 'Filter by date',
			'views.goalsTitle' => 'Goals & Challenges',
			'views.groupByType' => 'Group by type',
			'views.historyAchievementUnlocked' => ({required String title}) => 'Library achievements ${title}',
			'views.historyCleared' => 'History cleared',
			'views.historyConfirmDeleteBtn' => 'Delete',
			'views.historyEntryDeleted' => 'History entry deleted',
			'views.historyHint' => 'This shows start and completion dates from your media library.',
			'views.historyProgressChange' => ({required String from, required String to}) => 'Progress: ${from} → ${to}',
			'views.historyProgressSingle' => ({required String value}) => 'Progress: ${value}',
			'views.historyReadChange' => ({required String from, required String to}) => 'Read: ${from} → ${to}',
			'views.historyReadSingle' => ({required String value}) => 'Read: ${value}',
			'views.historyScoreChange' => ({required String from, required String to}) => 'Score: ${from} → ${to}',
			'views.historyStatusChange' => ({required String from, required String to}) => 'Status: ${from} → ${to}',
			'views.historyTitle' => 'Activity history',
			'views.homeTitle' => 'My library',
			'views.includeInProgress' => 'Include in-progress',
			'views.listAddTo' => 'Add to lists',
			'views.listAdded' => ({required String name}) => 'Added to “${name}”',
			'views.listBack' => 'Back to lists',
			'views.listColor' => 'Color',
			'views.listConfirmDelete' => ({required String name}) => 'Delete “${name}”? Its titles will stay in your library.',
			'views.listConfirmDeleteBtn' => 'Delete',
			'views.listCreate' => 'Create list',
			'views.listCreateFirst' => 'Create your first list',
			'views.listDelete' => 'Delete list',
			'views.listDeleted' => 'List deleted',
			'views.listDescription' => 'Description',
			'views.listDescriptionPlaceholder' => 'What is this collection about...',
			'views.listEdit' => 'Edit list',
			'views.listIcon' => 'Icon',
			'views.listLoadError' => 'Could not load lists',
			'views.listMetaUpdated' => ({required String titles, required String date}) => '${titles} · Updated ${date}',
			'views.listModal.cancel' => 'Cancel',
			'views.listModal.save' => 'Save',
			'views.listModal.saving' => 'Saving…',
			'views.listModalHint' => 'Choose a name and style for your collection.',
			'views.listName' => 'Name',
			'views.listNamePlaceholder' => 'e.g. Favorite Sci-Fi',
			'views.listNew' => '+ New list',
			'views.listPickerEmpty' => 'No lists yet',
			'views.listPickerTitle' => 'Add to lists',
			'views.listRemoveItem' => 'Remove from list',
			'views.listRemoved' => ({required String name}) => 'Removed from “${name}”',
			'views.listTitles' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} title', other: '${count} titles', zero: '0 titles', ), 
			'views.listTypeManual' => 'Manual list',
			'views.listTypeSmart' => 'Smart list',
			'views.listUpdated' => 'Updated',
			'views.listsCreate' => '+ Create list',
			'views.listsCreateHint' => 'Custom lists are not implemented yet — this section is being prepared.',
			'views.listsEmptyHint' => 'Gather titles into themed collections and come back to them any time.',
			'views.listsEmptyTitle' => 'Create your first collection',
			'views.listsHint' => 'Your own collections will live here: hand-picked watchlists, seasons, favorites and queues.',
			'views.listsPresetFavorites' => 'Favorites',
			'views.listsPresetSeason' => 'This season',
			'views.listsPresetWatchlist' => 'Watchlist',
			'views.listsTitle' => 'Lists',
			'views.noActivity' => 'No activity records',
			'views.noActivityForDate' => 'No activity records for the selected day',
			'views.noSeasons' => 'This TV show has no seasons yet.',
			'views.progressPrefix' => 'Progress:',
			'views.readPrefix' => 'Read:',
			'views.resetDate' => 'Reset date',
			'views.scaleMonths' => 'By month',
			'views.scaleYears' => 'By year',
			'views.scorePrefix' => 'Score:',
			'views.seasonsBack' => 'Back',
			'views.seasonsOf' => ({required String title}) => 'Seasons: ${title}',
			'views.smartBadge' => 'Smart',
			'views.smartCategories' => 'Media types',
			'views.smartCategoryAnime' => 'Anime',
			'views.smartCategoryBook' => 'Books',
			'views.smartCategoryGame' => 'Games',
			'views.smartCategoryManga' => 'Manga',
			'views.smartCategoryMovie' => 'Movies',
			'views.smartCategoryTvShow' => 'TV Shows',
			'views.smartCreator' => 'Studio, director or author',
			'views.smartCreatorPlaceholder' => 'e.g. Ghibli',
			'views.smartEditRules' => 'Edit rules',
			'views.smartLimit' => 'Limit',
			'views.smartLimitPlaceholder' => 'e.g. 50',
			'views.smartMaxChapters' => 'Max chapters',
			'views.smartMaxChaptersPlaceholder' => 'Max chapters',
			'views.smartMaxDuration' => 'Max duration (min)',
			'views.smartMaxDurationPlaceholder' => 'Max minutes',
			'views.smartMaxEpisodes' => 'Max episodes',
			'views.smartMaxEpisodesPlaceholder' => 'Max episodes',
			'views.smartMaxPages' => 'Max pages',
			'views.smartMaxPagesPlaceholder' => 'Max pages',
			'views.smartMinExternalRating' => 'Min external rating',
			'views.smartMinScore' => 'Min personal score',
			'views.smartOnlyUnrated' => 'Only unrated by me',
			'views.smartPresetHighRated' => 'Highly rated, planned (≥ 8.0)',
			'views.smartPresetMasterpieces' => 'Masterpieces (9–10 ★)',
			'views.smartPresetMovieNight' => 'Movie night (< 100 min)',
			'views.smartPresetShortAnime' => 'Short anime (≤ 13 ep.)',
			'views.smartPresetShortBooks' => 'Quick reads (≤ 250 pages)',
			'views.smartPresets' => 'Quick presets',
			'views.smartPreviewCount' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: 'Currently matching: ${n} title', other: 'Currently matching: ${n} titles', zero: 'Currently matching: 0 titles', ), 
			'views.smartReleaseStatusAnnounced' => 'Announced / Paused',
			'views.smartReleaseStatusAny' => 'Any',
			'views.smartReleaseStatusFinished' => 'Finished',
			'views.smartReleaseStatusLabel' => 'Work release status',
			'views.smartReleaseStatusReleasing' => 'Ongoing (Releasing)',
			'views.smartSectionPeriod' => 'Period & authorship',
			'views.smartSectionQuality' => 'Scores & quality',
			'views.smartSectionScope' => 'Library scope',
			'views.smartSectionSort' => 'Sort & limit',
			'views.smartSectionVolumes' => 'Volumes & limits',
			'views.smartSortAsc' => 'Ascending',
			'views.smartSortBy' => 'Sort by',
			'views.smartSortCreatedAt' => 'By date added',
			'views.smartSortDesc' => 'Descending',
			'views.smartSortExternalRating' => 'By ext. rating',
			'views.smartSortOrder' => 'Order',
			'views.smartSortReleaseYear' => 'By year',
			'views.smartSortScore' => 'By score',
			'views.smartSortTitle' => 'Alphabetically',
			'views.smartStatuses' => 'Statuses',
			'views.smartUnitChapters' => 'ch.',
			'views.smartUnitEpisodes' => 'ep.',
			'views.smartUnitMinutes' => 'min',
			'views.smartUnitPages' => 'pp.',
			'views.smartYearFrom' => 'Year from',
			'views.smartYearTo' => 'Year to',
			'views.statusPrefix' => 'Status:',
			'views.storageMigrate' => 'Migrate existing database and covers',
			'views.storageTitle' => 'Where to store data?',
			'views.tabActivity' => 'Activity',
			'views.tabChronicle' => 'Chronicle',
			'views.titleAdded' => 'Title added',
			'views.titleDeleted' => 'Title deleted',
			'views.undatedCompletedTitle' => ({required num count}) => 'Completed without a date (${count})',
			'views.yearAvgScore' => ({required String score}) => '★ ${score}',
			'views.yearFavorite' => ({required String title}) => 'Top of the year: ${title}',
			'views.yearSummaryCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count, one: '${count} title', other: '${count} titles', zero: '0 titles', ), 
			'views.calendarInDays' => ({required int days}) => 'In ${days} d.',
			'views.calendarChapterUnit' => 'ch.',
			'views.calendarEpisodeUnit' => 'ep.',
			'views.calendarSeriesUnit' => 'ep.',
			'views.calendarPageUnit' => 'p.',
			'views.calendarBacklogRemaining' => ({required int count, required String unit}) => '${count} ${unit} left',
			'views.calendarFinishFirst' => ({required String title}) => 'Finish first: ${title}',
			'views.calendarRelease' => 'Release',
			'views.calendarEpisodeShort' => 'Ep.',
			'views.calendarEveryDays' => ({required int days}) => 'every ${days} d.',
			'views.listMaxEpisodes' => ({required int count}) => '≤${count} ep.',
			'views.listMaxDuration' => ({required int count}) => '≤${count} min',
			'views.listMaxPages' => ({required int count}) => '≤${count} p.',
			'views.listMaxDurationCompact' => ({required int count}) => '≤${count}m',
			_ => null,
		};
	}
}
