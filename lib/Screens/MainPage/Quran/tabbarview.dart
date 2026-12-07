import 'package:iqra/Widgets/intro_back_guard.dart';
// ignore_for_file: prefer_const_constructors

import 'package:flutter/material.dart';
import 'package:iqra/Provider/theme_provider.dart';
import 'package:provider/provider.dart';
import 'package:flutter_intro/flutter_intro.dart';

import '../../../Helper/preference/saved_preferences.dart';
import '../../../Utils/utils.dart';
import 'Parah.dart';
import 'Surah.dart';
import 'Quranview.dart';
import 'para_arabic_screen.dart';
import '../../../Widgets/quran_index_search_delegate.dart';

class TabBarDemo extends StatefulWidget {
  const TabBarDemo({Key? key}) : super(key: key);

  @override
  State<TabBarDemo> createState() => _TabBarDemoState();
}

class _TabBarDemoState extends State<TabBarDemo>
    with SingleTickerProviderStateMixin {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    Future.delayed(const Duration(milliseconds: 200), () async {
      if (!mounted) return;

      // ── One-time intro guard ─────────────────────────────────────────
      final bool showTuts = await SavedPrefernces.getShowTutorials();
      final bool hasSeen = await SavedPrefernces.hasSeenTutorial('tabbar');
      if (!showTuts || hasSeen) return;
      // ────────────────────────────────────────────────────────────────

      if (mounted && _scaffoldKey.currentContext != null) {
        try {
          Intro.of(_scaffoldKey.currentContext!).start(group: 'tabbar');
          await SavedPrefernces.markTutorialSeen('tabbar');
        } catch (e) {
          debugPrint('Tabbar Intro Error: $e');
        }
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _openSearch(BuildContext context) {
    showQuranIndexSearch(
      context,
      searchType: _tabController.index == 0
          ? QuranIndexSearchType.surah
          : QuranIndexSearchType.para,
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, ThemeProvider theme) {
    return AppBar(
      elevation: 0,
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage("assets/images/BgImage.png"),
            fit: BoxFit.cover,
          ),
        ),
      ),
      backgroundColor: Colors.transparent,
      leading: IconButton(
        onPressed: () => Navigator.pop(context),
        iconSize: 20,
        color: theme.selectedTheme,
        icon: const Icon(Icons.arrow_back),
      ),
      centerTitle: true,
      title: Text(
        "Recite Quran",
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: theme.selectedTheme,
        ),
      ),
    );
  }

  Future<void> _handleLastRead(BuildContext context) async {
    final lastRead = await SavedPrefernces.getLastRead();

    if (lastRead == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No reading history found.")),
      );
      return;
    }

    final type = lastRead["type"];
    final id = lastRead["id"];
    final name = lastRead["name"];
    final count = lastRead["count"];
    final scrollOffset = (lastRead["scrollOffset"] as num?)?.toDouble();
    final lastReadAyat = (lastRead["lastReadAyat"] as int?);

    Widget? destination;

    if (type == "surah") {
      destination = QuranView(
        suratNumber: id,
        surahName: name,
        ayatCount: count,
        initialScrollOffset: scrollOffset,
        targetAyatNumber: lastReadAyat,
      );
    } else if (type == "para") {
      destination = ParaArabicScreen(
        parahCount: id.toString(),
        parahname: name,
        ayatInPara: int.tryParse(count?.toString() ?? "0"),
        initialScrollOffset: scrollOffset,
        targetAyatNumber: lastReadAyat,
      );
    }

    if (destination != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => destination!),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    var themeProvider = context.read<ThemeProvider>();

    return Intro(
      maskColor: themeProvider.selectedTheme.withOpacity(0.5),
      child: IntroBackGuard(
          child: SafeArea(
        child: Scaffold(
          key: _scaffoldKey,
          floatingActionButton: IntroStepBuilder(
            group: 'tabbar',
            order: 1,
            overlayBuilder: (params) => buildIntroOverlay(params,
                "Quickly jump back to where you left off reciting the Quran."),
            builder: (context, key) => FloatingActionButton.extended(
              key: key,
              foregroundColor: Colors.white,
              backgroundColor: themeProvider.selectedTheme,
              icon: const Icon(Icons.menu_book),
              label: const Text(
                "Last Read",
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onPressed: () => _handleLastRead(context),
            ),
          ),
          appBar: _buildAppBar(context, themeProvider),
          body: Column(
            children: <Widget>[
              Container(
                constraints: const BoxConstraints(maxHeight: 170.0),
                child: Material(
                  color: themeProvider.selectedTheme,
                  child: TabBar(
                    controller: _tabController,
                    onTap: (_) => setState(() {}),
                    labelStyle: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: themeProvider.selectedSecondary,
                        fontSize: 14),
                    labelColor: themeProvider.selectedSecondary,
                    unselectedLabelColor: themeProvider.selectedSecondary,
                    indicatorColor: themeProvider.selectedSecondary,
                    unselectedLabelStyle: TextStyle(
                        fontWeight: FontWeight.normal,
                        color: themeProvider.selectedSecondary,
                        fontSize: 14),
                    indicatorPadding:
                        const EdgeInsets.only(left: 10, right: 10, bottom: 5),
                    tabs: const [
                      Tab(text: "Surah"),
                      Tab(text: "Parah"),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Material(
                  color: Colors.white,
                  elevation: 2,
                  shadowColor: themeProvider.selectedTheme.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _openSearch(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.search_rounded,
                              color: themeProvider.selectedTheme, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _tabController.index == 0
                                  ? 'Search Surah by name or number…'
                                  : 'Search Para by name or number…',
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    Container(
                      height: MediaQuery.of(context).size.height,
                      width: MediaQuery.of(context).size.width,
                      decoration: const BoxDecoration(),
                    ),
                    Container(
                      height: MediaQuery.of(context).size.height,
                      width: MediaQuery.of(context).size.width,
                      decoration: BoxDecoration(
                        image: const DecorationImage(
                            image: AssetImage("assets/images/BgImage.png")),
                        color: Colors.grey[100],
                        borderRadius: const BorderRadius.only(
                          topRight: Radius.circular(40),
                          topLeft: Radius.circular(40),
                        ),
                      ),
                      child: TabBarView(
                        controller: _tabController,
                        children: const [
                          Surah(),
                          Parah(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      )),
    );
  }
}
