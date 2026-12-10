-- CivilConnect Migration 202612110002: Statement-Level Append-Only Triggers
-- Incremental migration for environments where 202612110001 was already applied prior to statement-level trigger hardening.

CREATE OR REPLACE FUNCTION public.forbid_row_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'Table % is append-only; % is prohibited', TG_TABLE_NAME, TG_OP;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_immutable_audit_logs ON public.audit_logs;
CREATE TRIGGER trg_immutable_audit_logs
  BEFORE UPDATE OR DELETE ON public.audit_logs
  FOR EACH STATEMENT EXECUTE FUNCTION public.forbid_row_mutation();

DROP TRIGGER IF EXISTS trg_immutable_ledger_transactions ON public.ledger_transactions;
CREATE TRIGGER trg_immutable_ledger_transactions
  BEFORE UPDATE OR DELETE ON public.ledger_transactions
  FOR EACH STATEMENT EXECUTE FUNCTION public.forbid_row_mutation();

DROP TRIGGER IF EXISTS trg_immutable_ledger_entries ON public.ledger_entries;
CREATE TRIGGER trg_immutable_ledger_entries
  BEFORE UPDATE OR DELETE ON public.ledger_entries
  FOR EACH STATEMENT EXECUTE FUNCTION public.forbid_row_mutation();

DROP TRIGGER IF EXISTS trg_immutable_consent_records ON public.consent_records;
CREATE TRIGGER trg_immutable_consent_records
  BEFORE UPDATE OR DELETE ON public.consent_records
  FOR EACH STATEMENT EXECUTE FUNCTION public.forbid_row_mutation();
