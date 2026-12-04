import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const QuizApp());
}

/* ==================== 主题 ==================== */
const kBg = Color(0xFF0B1220);
const kCard = Color(0xFF182338);
const kCard2 = Color(0xFF1F2C45);
const kLine = Color(0xFF2A3854);
const kTxt = Color(0xFFE8EEFC);
const kDim = Color(0xFF8FA3C4);
const kDim2 = Color(0xFF6B7F9E);
const kAcc = Color(0xFF3B82F6);
const kAcc2 = Color(0xFF60A5FA);
const kOk = Color(0xFF22C55E);
const kNo = Color(0xFFEF4444);
const kWarn = Color(0xFFF59E0B);
const kGold = Color(0xFFFBBF24);

class QuizApp extends StatelessWidget {
  const QuizApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '电气刷题',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(
          primary: kAcc, secondary: kAcc2, surface: kCard,
        ),
        fontFamily: null,
      ),
      home: const RootPage(),
    );
  }
}

/* ==================== 数据模型 ==================== */
class QCard {
  final String id, sec, q;
  final List<String> a;
  final bool must;
  final String lv; // basic / adv / over
  QCard(this.id, this.sec, this.q, this.a, this.must, this.lv);
}

class Choice {
  final String id, tag, q, e;
  final List<String> o;
  final int k;
  Choice(this.id, this.tag, this.q, this.o, this.k, this.e);
}

class Tf {
  final String id, s, e;
  final bool k;
  Tf(this.id, this.s, this.k, this.e);
}

class Cloze {
  final String id, q, a, src;
  Cloze(this.id, this.q, this.a, this.src);
}

class MatchPair {
  final String t, d;
  MatchPair(this.t, this.d);
}

class MatchSet {
  final String id, name;
  final List<MatchPair> pairs;
  MatchSet(this.id, this.name, this.pairs);
}

class Flow {
  final String id, q;
  final List<String> steps;
  Flow(this.id, this.q, this.steps);
}

class Bank {
  final List<QCard> cards;
  final List<Choice> choice;
  final List<Tf> tf;
  final List<Cloze> cloze;
  final List<MatchSet> match;
  final List<Flow> flow;
  Bank(this.cards, this.choice, this.tf, this.cloze, this.match, this.flow);

  static Bank fromJson(Map<String, dynamic> j) {
    List<QCard> cs = (j['cards'] as List).map((e) => QCard(
        e['id'], e['sec'], e['q'],
        (e['a'] as List).map((x) => x.toString()).toList(),
        e['must'] == true,
        (e['lv'] ?? 'basic').toString())).toList();
    List<Choice> ch = (j['choice'] as List).map((e) => Choice(
        e['id'], e['tag'], e['q'],
        (e['o'] as List).map((x) => x.toString()).toList(),
        e['k'] as int, (e['e'] ?? '').toString())).toList();
    List<Tf> tf = (j['tf'] as List).map((e) =>
        Tf(e['id'], e['s'], e['k'] == true, (e['e'] ?? '').toString())).toList();
    List<Cloze> cz = (j['cloze'] as List).map((e) =>
        Cloze(e['id'], e['q'], e['a'], (e['src'] ?? '').toString())).toList();
    List<MatchSet> mt = (j['match'] as List).map((e) => MatchSet(
        e['id'], e['name'],
        (e['pairs'] as List).map((p) => MatchPair(p['t'], p['d'])).toList())).toList();
    List<Flow> fl = (j['flow'] as List).map((e) => Flow(
        e['id'], e['q'],
        (e['steps'] as List).map((x) => x.toString()).toList())).toList();
    return Bank(cs, ch, tf, cz, mt, fl);
  }
}

/* ==================== 进度存储 ==================== */
class CardState {
  int box;
  DateTime? due;
  int n;
  int ok;
  CardState({this.box = 1, this.due, this.n = 0, this.ok = 0});
}

class Store {
  static const _k = 'dq_v1';
  final Map<String, CardState> cards = {};
  final Map<String, int> wrong = {};
  int ansTotal = 0, ansRight = 0;

  static const intervals = [0, 1, 2, 4, 8, 16, 30];

  CardState st(String id) => cards.putIfAbsent(id, () => CardState());

  bool isDue(String id) {
    final s = st(id);
    if (s.due == null) return true;
    return !s.due!.isAfter(DateTime.now());
  }

  void grade(String id, bool good) {
    final s = st(id);
    s.n++;
    if (good) {
      s.ok++;
      if (s.box < 6) s.box++;
    } else {
      s.box = 1;
    }
    final days = intervals[s.box];
    s.due = DateTime.now().add(Duration(days: days < 1 ? 1 : days));
  }

  void track(bool right) {
    ansTotal++;
    if (right) ansRight++;
  }

  void addWrong(String kind, String key) => wrong['$kind::$key'] = (wrong['$kind::$key'] ?? 0) + 1;
  void clearWrong(String kind, String key) => wrong.remove('$kind::$key');

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    final m = <String, dynamic>{
      'cards': cards.map((k, v) => MapEntry(k, {
            'b': v.box,
            'd': v.due?.millisecondsSinceEpoch ?? 0,
            'n': v.n,
            'o': v.ok,
          })),
      'wrong': wrong,
      'at': ansTotal,
      'ar': ansRight,
    };
    await p.setString(_k, jsonEncode(m));
  }

  static Future<Store> load() async {
    final s = Store();
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw == null) return s;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      (m['cards'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
        final cs = CardState();
        cs.box = v['b'] ?? 1;
        final d = v['d'] ?? 0;
        cs.due = d > 0 ? DateTime.fromMillisecondsSinceEpoch(d) : null;
        cs.n = v['n'] ?? 0;
        cs.ok = v['o'] ?? 0;
        s.cards[k] = cs;
      });
      (m['wrong'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
        s.wrong[k] = (v as num).toInt();
      });
      s.ansTotal = m['at'] ?? 0;
      s.ansRight = m['ar'] ?? 0;
    } catch (_) {}
    return s;
  }
}

/* ==================== 通用 UI ==================== */
class Tag extends StatelessWidget {
  final String text;
  final bool gold;
  const Tag(this.text, {super.key, this.gold = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: gold ? const Color(0xFF3A2A10) : kCard2,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: gold ? const Color(0xFF5C421A) : kLine),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 11, color: gold ? kGold : kDim)),
    );
  }
}

class PrimaryBtn extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final Color? color;
  final bool ghost;
  const PrimaryBtn(this.text, {super.key, this.onTap, this.color, this.ghost = false});
  @override
  Widget build(BuildContext context) {
    final bg = ghost ? kCard2 : (color ?? kAcc);
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Ink(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
              border: ghost ? Border.all(color: kLine) : null,
            ),
            padding: const EdgeInsets.symmetric(vertical: 15),
            child: Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: (color != null || ghost) ? kTxt : Colors.white,
                )),
          ),
        ),
      ),
    );
  }
}

class ProgressBar extends StatelessWidget {
  final double v;
  const ProgressBar(this.v, {super.key});
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: v.clamp(0.0, 1.0),
        minHeight: 5,
        backgroundColor: kCard2,
        valueColor: const AlwaysStoppedAnimation(kAcc),
      ),
    );
  }
}

/* ==================== 根页面 ==================== */
class RootPage extends StatefulWidget {
  const RootPage({super.key});
  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  Bank? bank;
  Store store = Store();
  int tab = 0;
  String? error;
  Widget? playing;
  String playingName = '';
  // 练习范围：basicOnly / basic / all
  String scope = 'basic';

  bool inScope(QCard c) {
    if (scope == 'all') return true;
    if (scope == 'basicOnly') return c.lv == 'basic';
    return c.lv == 'basic' || c.lv == 'adv';
  }

  void setScope(String s) {
    setState(() => scope = s);
  }

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final raw = await rootBundle.loadString('assets/data.json');
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final b = Bank.fromJson(j);
      final s = await Store.load();
      if (!mounted) return;
      setState(() {
        bank = b;
        store = s;
      });
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  Future<void> persist() async => store.save();

  void startMode(String m) {
    final b = bank!;
    Widget w;
    switch (m) {
      case 'card':
        w = CardsPage(bank: b, store: store, onChanged: persist, inScope: inScope);
        break;
      case 'choice':
        w = ChoicePage(bank: b, store: store, onChanged: persist, inScope: inScope);
        break;
      case 'tf':
        w = TfPage(bank: b, store: store, onChanged: persist);
        break;
      case 'cloze':
        w = ClozePage(bank: b, store: store, onChanged: persist);
        break;
      case 'match':
        w = MatchPage(bank: b, store: store, onChanged: persist);
        break;
      default:
        w = FlowPage(bank: b, store: store, onChanged: persist);
    }
    setState(() {
      playing = w;
      playingName = {
        'card': '闪卡', 'choice': '选择题', 'tf': '判断题',
        'cloze': '填空', 'match': '配对', 'flow': '流程排序'
      }[m]!;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.error_outline, color: kNo, size: 44),
              const SizedBox(height: 12),
              Text('题库加载失败\n$error',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kDim, fontSize: 13)),
            ]),
          ),
        ),
      );
    }
    if (bank == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: kAcc)),
      );
    }
    if (playing != null) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: kBg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: kTxt),
            onPressed: () => setState(() => playing = null),
          ),
          title: Text(playingName,
              style: const TextStyle(fontSize: 17, color: kTxt, fontWeight: FontWeight.w600)),
        ),
        body: playing,
      );
    }
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: tab,
          children: [
            HomePage(
              bank: bank!,
              store: store,
              onStart: startMode,
              scope: scope,
              inScope: inScope,
              onScope: setScope,
            ),
            WrongPage(bank: bank!, store: store, onChanged: persist),
            StatPage(bank: bank!, store: store, onChanged: persist),
            AboutPage(bank: bank!),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF0B1220),
          border: Border(top: BorderSide(color: kLine)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 58,
            child: Row(
              children: [
                _nav(0, Icons.play_circle_outline, '学习'),
                _nav(1, Icons.close, '错题'),
                _nav(2, Icons.bar_chart, '统计'),
                _nav(3, Icons.info_outline, '关于'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _nav(int i, IconData ic, String label) {
    final on = tab == i;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => tab = i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(ic, size: 20, color: on ? kAcc2 : kDim2),
            const SizedBox(height: 3),
            Text(label,
                style: TextStyle(fontSize: 10.5, color: on ? kAcc2 : kDim2)),
          ],
        ),
      ),
    );
  }
}

/* ==================== 首页 ==================== */
class HomePage extends StatelessWidget {
  final Bank bank;
  final Store store;
  final void Function(String) onStart;
  final String scope;
  final bool Function(QCard) inScope;
  final void Function(String) onScope;
  const HomePage({
    super.key,
    required this.bank,
    required this.store,
    required this.onStart,
    required this.scope,
    required this.inScope,
    required this.onScope,
  });

  @override
  Widget build(BuildContext context) {
    final pool = bank.cards.where(inScope).toList();
    final total = pool.length;
    final due = pool.where((c) => store.isDue(c.id)).length;
    final done = total - due;
    final pct = total == 0 ? 0 : (done / total * 100).round();

    final nBasic = bank.cards.where((c) => c.lv == 'basic').length;
    final nAdv = bank.cards.where((c) => c.lv == 'adv').length;

    final modes = [
      ['card', Icons.layers, '闪卡', '看题想答案，自评三档', '$total'],
      ['choice', Icons.check_circle_outline, '选择题', '四选一，错了看解析', '${bank.choice.length}'],
      ['tf', Icons.balance, '判断题', '一句话判对错', '${bank.tf.length}'],
      ['cloze', Icons.edit_note, '填空', '挖掉关键词补全', '${bank.cloze.length}'],
      ['match', Icons.swap_horiz, '配对', '术语连含义，一组一组过', '${bank.match.length}'],
      ['flow', Icons.timeline, '流程排序', '把现场步骤排对', '${bank.flow.length}'],
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(children: [
          const Text('电气刷题',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const Spacer(),
          Tag('错题 ${store.wrong.length}', gold: store.wrong.isNotEmpty),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF1C2B47), Color(0xFF152039)],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(due > 0 ? '今天该复习 $due 张闪卡' : '闪卡都刷完了，换模式巩固',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 4),
            Text(due > 0
                    ? '当前范围：${scope == 'basicOnly' ? '仅基础' : (scope == 'all' ? '全部' : '基础+进阶')}'
                    : '建议做一遍选择题和配对，把记得不牢的挑出来',
                style: const TextStyle(fontSize: 13, color: Color(0xFF9DB0CF))),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : done / total,
                minHeight: 8,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation(kAcc2),
              ),
            ),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('$done / $total 已掌握',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF9DB0CF))),
              Text('$pct%',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF9DB0CF))),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.55,
          children: modes.map((m) {
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onStart(m[0] as String),
              child: Ink(
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kLine),
                ),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(m[1] as IconData, size: 20, color: kAcc2),
                      const Spacer(),
                      Text(m[4] as String,
                          style: const TextStyle(fontSize: 12, color: kGold)),
                    ]),
                    const Spacer(),
                    Text(m[2] as String,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600, color: kTxt)),
                    const SizedBox(height: 2),
                    Text(m[3] as String,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: kDim2, height: 1.35)),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        const Text('练习范围',
            style: TextStyle(fontSize: 12, color: kDim2, letterSpacing: 1)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: _scopeBtn('basicOnly', '仅基础', '$nBasic'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _scopeBtn('basic', '基础+进阶', '${nBasic + nAdv}'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _scopeBtn('all', '全部', '${bank.cards.length}'),
          ),
        ]),
        const SizedBox(height: 12),
        const Center(
          child: Text(
              '助理岗默认「基础+进阶」。超纲题（111/3号报文、单片机、多轴同步）不必背。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: kDim2, height: 1.5)),
        ),
      ],
    );
  }

  Widget _scopeBtn(String key, String label, String count) {
    final on = scope == key;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onScope(key),
      child: Ink(
        decoration: BoxDecoration(
          color: on ? const Color(0x223B82F6) : kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? kAcc : kLine, width: 1.5),
        ),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Column(children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13, color: on ? kAcc2 : kDim)),
          const SizedBox(height: 2),
          Text(count,
              style: TextStyle(fontSize: 11, color: on ? kAcc2 : kDim2)),
        ]),
      ),
    );
  }
}

/* ==================== 闪卡 ==================== */
class CardsPage extends StatefulWidget {
  final Bank bank;
  final Store store;
  final Future<void> Function() onChanged;
  final bool Function(QCard) inScope;
  const CardsPage({super.key, required this.bank, required this.store,
      required this.onChanged, required this.inScope});
  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  late List<QCard> q;
  int i = 0;
  bool shown = false;

  @override
  void initState() {
    super.initState();
    final pool = widget.bank.cards.where(widget.inScope).toList();
    var list = pool.where((c) => widget.store.isDue(c.id)).toList();
    if (list.isEmpty) list = List.of(pool);
    list.shuffle();
    list.sort((a, b) {
      final ma = a.must ? 1 : 0, mb = b.must ? 1 : 0;
      if (ma != mb) return mb - ma;
      return widget.store.st(a.id).box - widget.store.st(b.id).box;
    });
    q = list.take(20).toList();
  }

  void nx(bool good) {
    final c = q[i];
    widget.store.grade(c.id, good);
    widget.store.track(good);
    if (good) {
      widget.store.clearWrong('card', c.id);
    } else {
      widget.store.addWrong('card', c.id);
    }
    widget.onChanged();
    setState(() {
      shown = false;
      i++;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (i >= q.length) return _Done(text: '这一轮完成了\n明天再来会按间隔重新出现');
    final c = q[i];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Row(children: [
          Text('闪卡 · ${i + 1}/${q.length}',
              style: const TextStyle(fontSize: 12, color: kDim2)),
          const Spacer(),
          Text('${((i / q.length) * 100).round()}%',
              style: const TextStyle(fontSize: 12, color: kDim2)),
        ]),
        const SizedBox(height: 8),
        ProgressBar(i / q.length),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, children: [
              Tag(c.must ? '必考' : c.sec, gold: c.must),
              Tag('第 ${widget.store.st(c.id).box} 档'),
            ]),
            const SizedBox(height: 12),
            Text(c.q,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600, height: 1.5, color: kTxt)),
          ]),
        ),
        const SizedBox(height: 12),
        if (!shown)
          PrimaryBtn('显示答案', onTap: () => setState(() => shown = true))
        else ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: c.a.map((line) => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    margin: const EdgeInsets.only(top: 8, right: 8),
                    width: 5, height: 5,
                    decoration: const BoxDecoration(color: kAcc, shape: BoxShape.circle),
                  ),
                  Expanded(
                    child: Text(line,
                        style: const TextStyle(fontSize: 15, height: 1.75, color: kTxt)),
                  ),
                ]),
              )).toList(),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: PrimaryBtn('忘了', color: kNo, onTap: () => nx(false))),
            const SizedBox(width: 8),
            Expanded(child: PrimaryBtn('模糊', color: kWarn, onTap: () => nx(false))),
            const SizedBox(width: 8),
            Expanded(child: PrimaryBtn('记住了', color: kOk, onTap: () => nx(true))),
          ]),
        ],
      ],
    );
  }
}

/* ==================== 选择题 ==================== */
class ChoicePage extends StatefulWidget {
  final Bank bank;
  final Store store;
  final Future<void> Function() onChanged;
  final bool Function(QCard) inScope;
  const ChoicePage({super.key, required this.bank, required this.store,
      required this.onChanged, required this.inScope});
  @override
  State<ChoicePage> createState() => _ChoicePageState();
}

class _ChoicePageState extends State<ChoicePage> {
  late List<Choice> q;
  int i = 0;
  int? picked;

  @override
  void initState() {
    super.initState();
    final allowed = <String>{};
    for (final c in widget.bank.cards) {
      if (widget.inScope(c)) allowed.add(c.q);
    }
    var pool = widget.bank.choice.where((x) => allowed.contains(x.q)).toList();
    if (pool.isEmpty) pool = List.of(widget.bank.choice);
    q = List.of(pool)..shuffle();
    q = q.take(15).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (i >= q.length) return _Done(text: '15 题做完了');
    final x = q[i];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Row(children: [
          Text('选择题 · ${i + 1}/${q.length}',
              style: const TextStyle(fontSize: 12, color: kDim2)),
          const Spacer(),
          Text('${((i / q.length) * 100).round()}%',
              style: const TextStyle(fontSize: 12, color: kDim2)),
        ]),
        const SizedBox(height: 8),
        ProgressBar(i / q.length),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Tag(x.tag),
            const SizedBox(height: 10),
            Text(x.q,
                style: const TextStyle(
                    fontSize: 16.5, fontWeight: FontWeight.w600, height: 1.5, color: kTxt)),
            const SizedBox(height: 14),
            ...List.generate(x.o.length, (idx) {
              final correct = idx == x.k;
              final isPicked = picked == idx;
              Color border = kLine;
              Color bg = kCard2;
              Color keyBg = kBg;
              if (picked != null) {
                if (correct) {
                  border = kOk; bg = const Color(0xFF123322); keyBg = kOk;
                } else if (isPicked) {
                  border = kNo; bg = const Color(0xFF3A1620); keyBg = kNo;
                }
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: picked != null
                      ? null
                      : () {
                          setState(() => picked = idx);
                          final right = correct;
                          widget.store.track(right);
                          if (right) {
                            widget.store.clearWrong('choice', x.q);
                          } else {
                            widget.store.addWrong('choice', x.q);
                          }
                          widget.onChanged();
                        },
                  child: Ink(
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: border, width: 1.5),
                    ),
                    padding: const EdgeInsets.all(13),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 24, height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: keyBg,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: picked == null ? kLine : border),
                        ),
                        child: Text(String.fromCharCode(65 + idx),
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: picked == null ? kDim : (correct || isPicked ? Colors.white : kDim))),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(x.o[idx],
                            style: const TextStyle(fontSize: 14.5, height: 1.5, color: kTxt)),
                      ),
                    ]),
                  ),
                ),
              );
            }),
          ]),
        ),
        if (picked != null) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kCard2,
              borderRadius: BorderRadius.circular(12),
              border: Border(
                left: BorderSide(color: picked == x.k ? kOk : kNo, width: 3),
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(picked == x.k ? '✓ 正确' : '✗ 不对',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: picked == x.k ? kOk : kNo)),
              if (x.e.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(x.e, style: const TextStyle(fontSize: 13.5, height: 1.6, color: kDim)),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          PrimaryBtn('下一题', onTap: () => setState(() {
                i++;
                picked = null;
              })),
        ],
      ],
    );
  }
}

/* ==================== 判断题 ==================== */
class TfPage extends StatefulWidget {
  final Bank bank;
  final Store store;
  final Future<void> Function() onChanged;
  const TfPage({super.key, required this.bank, required this.store, required this.onChanged});
  @override
  State<TfPage> createState() => _TfPageState();
}

class _TfPageState extends State<TfPage> {
  late List<Tf> q;
  int i = 0;
  bool? picked;

  @override
  void initState() {
    super.initState();
    q = List.of(widget.bank.tf)..shuffle();
    q = q.take(20).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (i >= q.length) return _Done(text: '做完了');
    final x = q[i];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Row(children: [
          Text('判断题 · ${i + 1}/${q.length}',
              style: const TextStyle(fontSize: 12, color: kDim2)),
          const Spacer(),
          Text('${((i / q.length) * 100).round()}%',
              style: const TextStyle(fontSize: 12, color: kDim2)),
        ]),
        const SizedBox(height: 8),
        ProgressBar(i / q.length),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kLine),
          ),
          child: Text(x.s,
              style: const TextStyle(
                  fontSize: 16.5, fontWeight: FontWeight.w600, height: 1.6, color: kTxt)),
        ),
        const SizedBox(height: 14),
        if (picked == null)
          Row(children: [
            Expanded(child: PrimaryBtn('对', color: kOk, onTap: () => pick(true, x))),
            const SizedBox(width: 10),
            Expanded(child: PrimaryBtn('错', color: kNo, onTap: () => pick(false, x))),
          ])
        else ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kCard2,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: BorderSide(color: picked == x.k ? kOk : kNo, width: 3)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(picked == x.k ? '✓ 判断正确' : '✗ 判断错了',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: picked == x.k ? kOk : kNo)),
              const SizedBox(height: 4),
              Text('正确答案：${x.k ? "对" : "错"}',
                  style: const TextStyle(fontSize: 13.5, color: kTxt)),
              if (x.e.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(x.e, style: const TextStyle(fontSize: 13, height: 1.6, color: kDim)),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          PrimaryBtn('下一题', onTap: () => setState(() {
                i++;
                picked = null;
              })),
        ],
      ],
    );
  }

  void pick(bool v, Tf x) {
    setState(() => picked = v);
    final right = v == x.k;
    widget.store.track(right);
    if (right) {
      widget.store.clearWrong('tf', x.s);
    } else {
      widget.store.addWrong('tf', x.s);
    }
    widget.onChanged();
  }
}

/* ==================== 填空 ==================== */
class ClozePage extends StatefulWidget {
  final Bank bank;
  final Store store;
  final Future<void> Function() onChanged;
  const ClozePage({super.key, required this.bank, required this.store, required this.onChanged});
  @override
  State<ClozePage> createState() => _ClozePageState();
}

class _ClozePageState extends State<ClozePage> {
  late List<Cloze> q;
  int i = 0;
  final ctl = TextEditingController();
  bool? result;

  @override
  void initState() {
    super.initState();
    q = List.of(widget.bank.cloze)..shuffle();
    q = q.take(15).toList();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  String norm(String s) => s
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp(r'[，。；、,.;:：（）()【】\[\]"“”‘’·]'), '')
      .toUpperCase()
      .replaceAll('／', '/');

  @override
  Widget build(BuildContext context) {
    if (i >= q.length) return _Done(text: '做完了');
    final x = q[i];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Row(children: [
          Text('填空 · ${i + 1}/${q.length}',
              style: const TextStyle(fontSize: 12, color: kDim2)),
          const Spacer(),
          Text('${((i / q.length) * 100).round()}%',
              style: const TextStyle(fontSize: 12, color: kDim2)),
        ]),
        const SizedBox(height: 8),
        ProgressBar(i / q.length),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x.q,
                style: const TextStyle(fontSize: 15.5, height: 1.75, color: kTxt)),
            const SizedBox(height: 14),
            TextField(
              controller: ctl,
              enabled: result == null,
              style: const TextStyle(color: kTxt, fontSize: 15),
              decoration: InputDecoration(
                hintText: '填上 ____ 处的内容',
                hintStyle: const TextStyle(color: kDim2, fontSize: 14),
                filled: true,
                fillColor: kCard2,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: kLine),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: kLine),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: kAcc, width: 1.5),
                ),
              ),
              onSubmitted: (_) => submit(x),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        if (result == null)
          PrimaryBtn('提交', onTap: () => submit(x))
        else ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kCard2,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: BorderSide(color: result! ? kOk : kNo, width: 3)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(result! ? '✓ 对了' : '✗ 答案是 ${x.a}',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: result! ? kOk : kNo)),
              if (x.src.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text('出处：${x.src}',
                    style: const TextStyle(fontSize: 12.5, color: kDim2)),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          PrimaryBtn('下一题', onTap: () => setState(() {
                i++;
                result = null;
                ctl.clear();
              })),
        ],
      ],
    );
  }

  void submit(Cloze x) {
    final v = ctl.text.trim();
    final na = norm(x.a);
    final nv = norm(v);
    final right = nv.isNotEmpty && (nv == na || (na.contains(nv) && nv.length >= 2));
    setState(() => result = right);
    widget.store.track(right);
    if (right) {
      widget.store.clearWrong('cloze', x.q);
    } else {
      widget.store.addWrong('cloze', x.q);
    }
    widget.onChanged();
  }
}

/* ==================== 配对 ==================== */
class MatchPage extends StatefulWidget {
  final Bank bank;
  final Store store;
  final Future<void> Function() onChanged;
  const MatchPage({super.key, required this.bank, required this.store, required this.onChanged});
  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  late List<MatchSet> groups;
  int gi = 0;
  int? selL;
  Set<int> done = {};
  Set<int> flashBad = {};

  @override
  void initState() {
    super.initState();
    groups = List.of(widget.bank.match)..shuffle();
  }

  List<int> _order(int n, int seed) {
    final l = List.generate(n, (i) => i);
    l.shuffle();
    return l;
  }

  @override
  Widget build(BuildContext context) {
    if (gi >= groups.length) return _Done(text: '${groups.length} 组全部配完');
    final g = groups[gi];
    final leftOrder = _order(g.pairs.length, gi * 7);
    final rightOrder = _order(g.pairs.length, gi * 13 + 3);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Row(children: [
          Text('配对 · ${gi + 1}/${groups.length}',
              style: const TextStyle(fontSize: 12, color: kDim2)),
          const Spacer(),
          Text(g.name, style: const TextStyle(fontSize: 12, color: kDim2)),
        ]),
        const SizedBox(height: 8),
        ProgressBar(gi / groups.length),
        const SizedBox(height: 14),
        Row(children: [
          const Expanded(
            child: Center(
              child: Text('术语',
                  style: TextStyle(fontSize: 11, color: kDim2, letterSpacing: 1)),
            ),
          ),
          const Expanded(
            child: Center(
              child: Text('含义',
                  style: TextStyle(fontSize: 11, color: kDim2, letterSpacing: 1)),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(
              children: leftOrder.map((idx) {
                final isDone = done.contains(idx);
                final isSel = selL == idx;
                final isBad = flashBad.contains(idx);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: isDone ? null : () => setState(() => selL = idx),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: isSel ? const Color(0xFF22304D) : const Color(0xFF1B2740),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: isBad ? kNo : (isSel ? kAcc : kLine), width: 1.5),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      child: Opacity(
                        opacity: isDone ? 0.35 : 1,
                        child: Text(g.pairs[idx].t,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: kTxt,
                                height: 1.4)),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              children: rightOrder.map((idx) {
                final isDone = done.contains(idx);
                final isBad = flashBad.contains(idx);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: isDone ? null : () => _tapR(g, idx),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: kCard2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isBad ? kNo : kLine, width: 1.5),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      child: Opacity(
                        opacity: isDone ? 0.35 : 1,
                        child: Text(g.pairs[idx].d,
                            style: const TextStyle(
                                fontSize: 12.5, color: kTxt, height: 1.45)),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ]),
      ],
    );
  }

  void _tapR(MatchSet g, int idx) {
    if (selL == null) return;
    if (selL == idx) {
      final l = selL!;
      setState(() {
        done.add(l);
        selL = null;
      });
      widget.store.track(true);
      if (done.length == g.pairs.length) {
        Future.delayed(const Duration(milliseconds: 380), () {
          if (!mounted) return;
          setState(() {
            gi++;
            done = {};
            selL = null;
          });
        });
      }
    } else {
      final l = selL!;
      setState(() {
        flashBad.add(idx);
        flashBad.add(l);
        selL = null;
      });
      widget.store.track(false);
      widget.store.addWrong('match', g.name);
      widget.onChanged();
      Future.delayed(const Duration(milliseconds: 420), () {
        if (!mounted) return;
        setState(() {
          flashBad.remove(idx);
          flashBad.remove(l);
        });
      });
    }
  }
}

/* ==================== 流程排序 ==================== */
class FlowPage extends StatefulWidget {
  final Bank bank;
  final Store store;
  final Future<void> Function() onChanged;
  const FlowPage({super.key, required this.bank, required this.store, required this.onChanged});
  @override
  State<FlowPage> createState() => _FlowPageState();
}

class _FlowPageState extends State<FlowPage> {
  late List<Flow> q;
  int i = 0;
  List<int> picked = [];
  bool? okAll;

  @override
  void initState() {
    super.initState();
    q = List.of(widget.bank.flow)..shuffle();
  }

  @override
  Widget build(BuildContext context) {
    if (i >= q.length) return _Done(text: '全部排完');
    final x = q[i];
    final order = List.generate(x.steps.length, (k) => k)..shuffle();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Row(children: [
          Text('流程排序 · ${i + 1}/${q.length}',
              style: const TextStyle(fontSize: 12, color: kDim2)),
          const Spacer(),
          Text('${((i / q.length) * 100).round()}%',
              style: const TextStyle(fontSize: 12, color: kDim2)),
        ]),
        const SizedBox(height: 8),
        ProgressBar(i / q.length),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x.q,
                style: const TextStyle(
                    fontSize: 16.5, fontWeight: FontWeight.w600, height: 1.5, color: kTxt)),
            const SizedBox(height: 6),
            const Text('按正确顺序依次点击',
                style: TextStyle(fontSize: 12, color: kDim2)),
            const SizedBox(height: 12),
            if (picked.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(picked.length, (n) {
                  final s = x.steps[picked[n]];
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: kAcc,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('${n + 1}. ${s.length > 14 ? s.substring(0, 14) + '…' : s}',
                        style: const TextStyle(fontSize: 12, color: Colors.white)),
                  );
                }),
              ),
            if (picked.isNotEmpty) const SizedBox(height: 12),
            ...order.map((k) {
              final used = picked.contains(k);
              return Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: (used || okAll != null)
                      ? null
                      : () {
                          setState(() => picked.add(k));
                          if (picked.length == x.steps.length) check(x);
                        },
                  child: Ink(
                    decoration: BoxDecoration(
                      color: kCard2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: used ? kOk : kLine, width: 1.5),
                    ),
                    padding: const EdgeInsets.all(13),
                    child: Opacity(
                      opacity: used ? 0.35 : 1,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 22, height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: used ? kOk : kBg,
                            shape: BoxShape.circle,
                            border: Border.all(color: used ? kOk : kLine),
                          ),
                          child: Text(used ? '✓' : '?',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: used ? Colors.black : kDim)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(x.steps[k],
                              style: const TextStyle(fontSize: 14, height: 1.5, color: kTxt)),
                        ),
                      ]),
                    ),
                  ),
                ),
              );
            }),
          ]),
        ),
        if (okAll != null) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kCard2,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: BorderSide(color: okAll! ? kOk : kNo, width: 3)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(okAll! ? '✓ 顺序完全正确' : '✗ 正确顺序是',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: okAll! ? kOk : kNo)),
              if (!okAll!) ...[
                const SizedBox(height: 6),
                ...List.generate(x.steps.length, (n) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('${n + 1}. ${x.steps[n]}',
                          style: const TextStyle(fontSize: 13, height: 1.5, color: kTxt)),
                    )),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          PrimaryBtn('下一题', onTap: () => setState(() {
                i++;
                picked = [];
                okAll = null;
              })),
        ],
      ],
    );
  }

  void check(Flow x) {
    final ok = List.generate(picked.length, (n) => picked[n] == n).every((e) => e);
    setState(() => okAll = ok);
    widget.store.track(ok);
    if (!ok) {
      widget.store.addWrong('flow', x.q);
    } else {
      widget.store.clearWrong('flow', x.q);
    }
    widget.onChanged();
  }
}

/* ==================== 结束页 ==================== */
class _Done extends StatelessWidget {
  final String text;
  const _Done({required this.text});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.check_circle_outline, size: 54, color: kOk),
        const SizedBox(height: 14),
        Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, color: kDim, height: 1.7)),
        const SizedBox(height: 20),
        const Text('用左上角返回键回首页',
            style: TextStyle(fontSize: 12, color: kDim2)),
      ]),
    );
  }
}

/* ==================== 错题本 ==================== */
class WrongPage extends StatefulWidget {
  final Bank bank;
  final Store store;
  final Future<void> Function() onChanged;
  const WrongPage({super.key, required this.bank, required this.store, required this.onChanged});
  @override
  State<WrongPage> createState() => _WrongPageState();
}

class _WrongPageState extends State<WrongPage> {
  /// 记录哪些错题处于展开状态（key 为 wrong map 的完整键）
  final Set<String> expanded = {};

  @override
  Widget build(BuildContext context) {
    final bank = widget.bank;
    final store = widget.store;
    final keys = store.wrong.keys.toList()
      ..sort((a, b) => (store.wrong[b] ?? 0).compareTo(store.wrong[a] ?? 0));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(children: [
          const Text('错题本',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const Spacer(),
          Tag('${keys.length} 条'),
        ]),
        const SizedBox(height: 6),
        const Text('点卡片展开看完整答案',
            style: TextStyle(fontSize: 12, color: kDim2)),
        const SizedBox(height: 14),
        if (keys.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 60),
            child: Column(children: [
              Icon(Icons.check_circle_outline, size: 48, color: kDim2),
              SizedBox(height: 12),
              Text('还没有错题',
                  style: TextStyle(fontSize: 15, color: kDim2)),
              SizedBox(height: 4),
              Text('做错的题会收集到这里，点开能看完整答案',
                  style: TextStyle(fontSize: 12.5, color: kDim2)),
            ]),
          ),
        ...keys.map((k) => _buildItem(bank, store, k)),
      ],
    );
  }

  Widget _buildItem(Bank bank, Store store, String k) {
    final parts = k.split('::');
    final kind = parts[0];
    final key = parts.sublist(1).join('::');
    final isOpen = expanded.contains(k);

    final label = {
          'card': '闪卡', 'choice': '选择题', 'tf': '判断题',
          'cloze': '填空', 'match': '配对', 'flow': '流程'
        }[kind] ??
        kind;

    // 标题：闪卡的 key 是内部 id，要换成题干
    String title = key;
    QCard? cd;
    if (kind == 'card') {
      for (final c in bank.cards) {
        if (c.id == key) {
          cd = c;
          title = c.q;
          break;
        }
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isOpen ? kAcc : kLine, width: 1.2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          setState(() {
            if (isOpen) {
              expanded.remove(k);
            } else {
              expanded.add(k);
            }
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Tag(label),
              const SizedBox(width: 6),
              Tag('错 ${store.wrong[k]} 次'),
              const Spacer(),
              Text(isOpen ? '收起 ▴' : '展开 ▾',
                  style: const TextStyle(fontSize: 11, color: kDim2)),
            ]),
            const SizedBox(height: 10),
            Text(title,
                style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                    color: kTxt)),
            if (isOpen) ...[
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                height: 1,
                color: kLine,
              ),
              ..._detail(bank, kind, key, cd),
            ],
            const SizedBox(height: 10),
            PrimaryBtn('已掌握，移出', ghost: true, onTap: () {
              setState(() {
                store.clearWrong(kind, key);
                expanded.remove(k);
              });
              widget.onChanged();
            }),
          ]),
        ),
      ),
    );
  }

  /* ---------- 各题型的详情 ---------- */
  List<Widget> _detail(Bank bank, String kind, String key, QCard? cd) {
    final out = <Widget>[];

    void label(String t) => out.add(Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text(t,
              style: const TextStyle(
                  fontSize: 11.5,
                  color: kAcc2,
                  fontWeight: FontWeight.w600,
                  letterSpacing: .5)),
        ));

    void line(String t, {bool bullet = false, Color? color, bool bold = false}) =>
        out.add(Padding(
          padding: EdgeInsets.only(bottom: 6, left: bullet ? 12 : 0),
          child: Text(t,
              style: TextStyle(
                  fontSize: 14,
                  height: 1.7,
                  color: color ?? kTxt,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.normal)),
        ));

    if (kind == 'card') {
      if (cd != null) {
        label('完整答案');
        for (final l in cd.a) {
          line(l, bullet: true);
        }
      } else {
        line('（题库中未找到这道题）', color: kDim2);
      }
      return out;
    }

    if (kind == 'choice') {
      Choice? found;
      for (final x in bank.choice) {
        if (x.q == key) {
          found = x;
          break;
        }
      }
      if (found == null) {
        line('（未找到该题）', color: kDim2);
        return out;
      }
      final ch = found;
      label('选项');
      for (var i = 0; i < ch.o.length; i++) {
        final right = i == ch.k;
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: right ? kOk : kCard2,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: right ? kOk : kLine),
              ),
              child: Text(String.fromCharCode(65 + i),
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: right ? Colors.black : kDim2)),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(ch.o[i],
                  style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: right ? kOk : kTxt)),
            ),
          ]),
        ));
      }
      if (ch.e.isNotEmpty) {
        label('解析');
        line(ch.e, color: kDim);
      }
      return out;
    }

    if (kind == 'tf') {
      Tf? t;
      for (final x in bank.tf) {
        if (x.s == key) {
          t = x;
          break;
        }
      }
      if (t == null) {
        line('（未找到该题）', color: kDim2);
        return out;
      }
      label('正确答案');
      line(t.k ? '对' : '错', color: kOk, bold: true);
      if (t.e.isNotEmpty) {
        label('说明');
        line(t.e, color: kDim);
      }
      return out;
    }

    if (kind == 'cloze') {
      Cloze? cz;
      for (final x in bank.cloze) {
        if (x.q == key) {
          cz = x;
          break;
        }
      }
      if (cz == null) {
        line('（未找到该题）', color: kDim2);
        return out;
      }
      label('答案');
      line(cz.a, color: kOk, bold: true);
      if (cz.src.isNotEmpty) {
        label('出处');
        line(cz.src, color: kDim2);
      }
      return out;
    }

    if (kind == 'match') {
      MatchSet? ms;
      for (final x in bank.match) {
        if (x.name == key) {
          ms = x;
          break;
        }
      }
      if (ms == null) {
        line('（未找到该组）', color: kDim2);
        return out;
      }
      label('正确配对');
      for (final p in ms.pairs) {
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: RichText(
            text: TextSpan(children: [
              TextSpan(
                  text: p.t,
                  style: const TextStyle(
                      fontSize: 14,
                      color: kTxt,
                      fontWeight: FontWeight.w600,
                      height: 1.6)),
              const TextSpan(
                  text: '  →  ',
                  style: TextStyle(fontSize: 14, color: kDim2)),
              TextSpan(
                  text: p.d,
                  style: const TextStyle(
                      fontSize: 14, color: kDim, height: 1.6)),
            ]),
          ),
        ));
      }
      return out;
    }

    if (kind == 'flow') {
      Flow? f;
      for (final x in bank.flow) {
        if (x.q == key) {
          f = x;
          break;
        }
      }
      if (f == null) {
        line('（未找到该题）', color: kDim2);
        return out;
      }
      label('正确顺序');
      for (var i = 0; i < f.steps.length; i++) {
        line('${i + 1}. ${f.steps[i]}');
      }
      return out;
    }

    return out;
  }
}

/* ==================== 统计 ==================== */
class StatPage extends StatelessWidget {
  final Bank bank;
  final Store store;
  final Future<void> Function() onChanged;
  const StatPage({super.key, required this.bank, required this.store, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final total = bank.cards.length;
    final learned = bank.cards.where((c) => store.st(c.id).n > 0).length;
    final mastered = bank.cards.where((c) => store.st(c.id).box >= 4).length;
    final acc = store.ansTotal == 0 ? 0 : (store.ansRight / store.ansTotal * 100).round();

    final bySec = <String, List<int>>{};
    for (final c in bank.cards) {
      final e = bySec.putIfAbsent(c.sec, () => [0, 0]);
      e[1]++;
      if (store.st(c.id).box >= 4) e[0]++;
    }
    final secs = bySec.entries.toList()
      ..sort((a, b) => b.value[1].compareTo(a.value[1]));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const Text('统计',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 2.0,
          children: [
            _statBox('已学闪卡', '$learned / $total'),
            _statBox('进入掌握', '$mastered'),
            _statBox('答题正确率', '$acc%'),
            _statBox('累计作答', '${store.ansTotal}'),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('各章节掌握度',
                style: TextStyle(
                    fontSize: 16.5, fontWeight: FontWeight.w600, color: kTxt)),
            const SizedBox(height: 12),
            ...secs.map((e) {
              final pct = e.value[1] == 0 ? 0 : (e.value[0] / e.value[1] * 100).round();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  SizedBox(
                    width: 92,
                    child: Text(e.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: kDim)),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: pct / 100,
                        minHeight: 7,
                        backgroundColor: kCard2,
                        valueColor: const AlwaysStoppedAnimation(kAcc),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    child: Text('$pct%',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 11, color: kDim2)),
                  ),
                ]),
              );
            }),
          ]),
        ),
      ],
    );
  }

  Widget _statBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(value,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w700, color: kAcc2)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: kDim2)),
        ],
      ),
    );
  }
}

/* ==================== 关于 ==================== */
class AboutPage extends StatelessWidget {
  final Bank bank;
  const AboutPage({super.key, required this.bank});

  @override
  Widget build(BuildContext context) {
    final items = [
      '全部题目来自《自动化常见问题.docx》，共切出 ${bank.cards.length} 道问答。',
      '选择题与判断题由题库内容加工：数字考点和配对表是人工校订的，判断题错项只做数字篡改，避免出现读起来就不对的假题。',
      '闪卡用间隔重复：答对升一档，间隔依次 1/2/4/8/16/30 天；答错回第一档，明天再出现。',
      '进度存在本机，不联网、不上传。',
    ];
    final stats = [
      '闪卡 ${bank.cards.length} 张',
      '选择题 ${bank.choice.length} 题',
      '判断题 ${bank.tf.length} 题',
      '填空 ${bank.cloze.length} 题',
      '配对 ${bank.match.length} 组',
      '流程排序 ${bank.flow.length} 组',
    ];
    final tips = [
      '第 1 遍：闪卡全过一遍，不要求记住，先混个脸熟。',
      '第 2 遍：做选择题，错的当场看解析，再回错题本过一遍。',
      '第 3 遍：配对加流程排序，对应面试里说不说得出来。',
      '考前：只看错题本，别从第一张重新刷。',
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const Text('关于',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        _section('这份题库怎么来的', items),
        _section('建议的刷法', tips),
        _section('题库统计', stats),
      ],
    );
  }

  Widget _section(String title, List<String> lines) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kLine),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: const TextStyle(
                fontSize: 16.5, fontWeight: FontWeight.w600, color: kTxt)),
        const SizedBox(height: 10),
        ...lines.map((l) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  margin: const EdgeInsets.only(top: 8, right: 8),
                  width: 5, height: 5,
                  decoration: const BoxDecoration(color: kAcc, shape: BoxShape.circle),
                ),
                Expanded(
                  child: Text(l,
                      style: const TextStyle(fontSize: 13.5, height: 1.7, color: kTxt)),
                ),
              ]),
            )),
      ]),
    );
  }
}
