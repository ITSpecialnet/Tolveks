-- Создаёт три БД, которые ожидает Tolvex API:
--   main     — основная БД с бизнес-данными
--   internal — служебные данные
--   jobs     — Hangfire (фоновые задачи)
--
-- Скрипт запускается postgres'ом ОДИН раз — при первой инициализации
-- кластера (когда volume пустой). При последующих запусках уже не выполняется.
CREATE DATABASE main;
CREATE DATABASE internal;
CREATE DATABASE jobs;
