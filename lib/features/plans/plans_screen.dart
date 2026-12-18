import 'package:dayflow/features/plans/monthly_plan_view.dart';
import 'package:dayflow/features/plans/weekly_plan_view.dart';
import 'package:flutter/material.dart';

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  int _segment = 0; // 0=周计划, 1=月计划

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('计划与目标'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    icon: Icon(Icons.view_week_rounded, size: 18),
                    label: Text('周计划'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.calendar_month_rounded, size: 18),
                    label: Text('月计划'),
                  ),
                ],
                selected: {_segment},
                onSelectionChanged: (v) => setState(() => _segment = v.first),
              ),
            ),
          ),
        ),
      ),
      body: _segment == 0 ? const WeeklyPlanView() : const MonthlyPlanView(),
    );
  }
}
