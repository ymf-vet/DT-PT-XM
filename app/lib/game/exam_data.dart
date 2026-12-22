// 执业兽医考试预览：真题题库模型（来源为公开网络历年真题整理版，非官方发布）。
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// 一道真题。
class ExamQuestion {
  final String id;
  final int year;
  final String subject; // 基础科目 / 预防科目 / 临床科目 / 综合应用科目
  final String course; // 对应大纲课程，如 动物解剖学
  final String stem;
  final List<String> options;
  final int answer;
  final String explain;
  final String source;

  const ExamQuestion({
    required this.id,
    required this.year,
    required this.subject,
    required this.course,
    required this.stem,
    required this.options,
    required this.answer,
    required this.explain,
    required this.source,
  });

  factory ExamQuestion.fromJson(Map<String, dynamic> j) => ExamQuestion(
        id: j['id'].toString(),
        year: (j['year'] as num).toInt(),
        subject: (j['subject'] ?? '').toString(),
        course: (j['course'] ?? '').toString(),
        stem: j['stem'].toString(),
        options: (j['options'] as List).map((e) => e.toString()).toList(),
        answer: (j['answer'] as num).toInt(),
        explain: (j['explain'] ?? '').toString(),
        source: (j['source'] ?? '').toString(),
      );

  /// 正确选项的文字。
  String get answerText => options[answer];
}

/// 考试大纲课程。
class SyllabusCourse {
  final String name;
  final String subject;
  final List<SyllabusUnit> units;

  const SyllabusCourse({required this.name, required this.subject, required this.units});

  factory SyllabusCourse.fromJson(Map<String, dynamic> j, String subject) => SyllabusCourse(
        name: j['course'].toString(),
        subject: subject,
        units: (j['units'] as List)
            .map((e) => SyllabusUnit.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );

  int get pointCount => units.fold(0, (s, u) => s + u.pointCount);
}

class SyllabusUnit {
  final String name;
  final List<SyllabusItem> items;

  const SyllabusUnit({required this.name, required this.items});

  factory SyllabusUnit.fromJson(Map<String, dynamic> j) => SyllabusUnit(
        name: j['name'].toString(),
        items: (j['items'] as List)
            .map((e) => SyllabusItem.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );

  int get pointCount => items.fold(0, (s, i) => s + i.points.length);
}

class SyllabusItem {
  final String name;
  final List<String> points;

  const SyllabusItem({required this.name, required this.points});

  factory SyllabusItem.fromJson(Map<String, dynamic> j) => SyllabusItem(
        name: j['name'].toString(),
        points: (j['points'] as List).map((e) => e.toString()).toList(),
      );
}

/// 整个大纲。
class Syllabus {
  final String source;
  final String url;
  final List<SyllabusCourse> courses;

  const Syllabus({required this.source, required this.url, required this.courses});

  factory Syllabus.fromJson(Map<String, dynamic> j) {
    final courses = <SyllabusCourse>[];
    for (final c in (j['courses'] as List)) {
      final m = (c as Map).cast<String, dynamic>();
      courses.add(SyllabusCourse.fromJson(m, (m['subject'] ?? '').toString()));
    }
    return Syllabus(
      source: (j['source'] ?? '').toString(),
      url: (j['url'] ?? '').toString(),
      courses: courses,
    );
  }

  List<SyllabusCourse> inSubject(String subject) =>
      courses.where((c) => c.subject == subject).toList();

  int get pointCount => courses.fold(0, (s, c) => s + c.pointCount);
}

/// 整个真题题库。
class ExamData {
  final String version;
  final String disclaimer;
  final List<ExamQuestion> questions;
  final List<int> years;
  final List<String> subjects;

  const ExamData({
    required this.version,
    required this.disclaimer,
    required this.questions,
    required this.years,
    required this.subjects,
  });

  factory ExamData.fromJson(Map<String, dynamic> j) => ExamData(
        version: (j['version'] ?? '').toString(),
        disclaimer: (j['disclaimer'] ?? '').toString(),
        questions: (j['questions'] as List)
            .map((e) => ExamQuestion.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        years: (j['years'] as List?)?.map((e) => (e as num).toInt()).toList() ?? const [],
        subjects: (j['subjects'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );

  static Future<ExamData> load() async {
    final raw = await rootBundle.loadString('assets/exam/questions.json');
    return ExamData.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
  }

  List<ExamQuestion> bySubject(String subject) =>
      questions.where((q) => q.subject == subject).toList();

  List<ExamQuestion> inCategory(String category) => bySubject(category);

  int countOf(String subject) => questions.where((q) => q.subject == subject).length;

  /// 按大纲课程分组统计（用于大纲页显示每门课有多少真题）。
  Map<String, int> get courseCounts {
    final m = <String, int>{};
    for (final q in questions) {
      if (q.course.isEmpty) continue;
      m[q.course] = (m[q.course] ?? 0) + 1;
    }
    return m;
  }
}

/// 真题生成的连线对：一个概念 ↔ 它的正确描述。
class ExamPair {
  final String left;
  final String right;
  final String category;
  final String ref;
  final int year;

  const ExamPair({
    required this.left,
    required this.right,
    required this.category,
    required this.ref,
    required this.year,
  });
}
