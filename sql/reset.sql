-- reset: drop for clean demos

DROP VIEW  IF EXISTS member_dashboard_view;

DROP TABLE IF EXISTS class_registration CASCADE;
DROP TABLE IF EXISTS group_class        CASCADE;
DROP TABLE IF EXISTS pt_session         CASCADE;
DROP TABLE IF EXISTS availability       CASCADE;
DROP TABLE IF EXISTS fitness_goal       CASCADE;
DROP TABLE IF EXISTS health_metric      CASCADE;
DROP TABLE IF EXISTS room               CASCADE;
DROP TABLE IF EXISTS trainer            CASCADE;
DROP TABLE IF EXISTS member             CASCADE;