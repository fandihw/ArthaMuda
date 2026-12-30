import { invalid,type Tx,type Owner } from "../../shared/http/private-api";
import { recent } from "../finance/read-transactions";

export async function balance(tx:Tx,user:string) {
  const [row]=await tx.$queryRaw<{balance_idr:string;balance_version:string}[]>`
    SELECT (coalesce((SELECT sum(CASE type WHEN 'income' THEN amount_idr ELSE -amount_idr END)
      FROM public.transactions WHERE user_id=u.id),0) + coalesce((SELECT sum(delta_idr)
      FROM public.balance_adjustments WHERE user_id=u.id),0))::text AS balance_idr,
      u.balance_version::text FROM public.users u WHERE u.id=${user}::uuid`;
  return row;
}

function percentage(n:bigint,d:bigint) {
  if(d===0n)return "0.00";
  const magnitude=n<0n?-n:n;
  const rounded=(2n*magnitude*10000n+d)/(2n*d);
  return (n<0n&&rounded?"-":"")+(rounded/100n)+"."+(rounded%100n).toString().padStart(2,"0");
}
export async function monthly(tx:Tx,owner:Owner,month:string) {
  const current=owner.today.slice(0,7);
  if(!/^\d{4}-(0[1-9]|1[0-2])$/.test(month)||month.startsWith("0000")||month>current)invalid();
  const from=month+"-01";
  const [sums]=await tx.$queryRaw<{income_idr:string;expense_idr:string;previous_month_expense_idr:string}[]>`
    SELECT coalesce(sum(amount_idr) FILTER(WHERE type='income' AND transaction_date>=${from}::date),0)::text income_idr,
      coalesce(sum(amount_idr) FILTER(WHERE type='expense' AND transaction_date>=${from}::date),0)::text expense_idr,
      coalesce(sum(amount_idr) FILTER(WHERE type='expense' AND transaction_date<${from}::date),0)::text previous_month_expense_idr
    FROM public.transactions WHERE user_id=${owner.id}::uuid AND transaction_date >= ${from}::date-interval '1 month'
      AND transaction_date < ${from}::date+interval '1 month'`;
  const rows=await tx.$queryRaw<{id:string;name:string;icon_key:string;is_archived:boolean;expense_idr:string}[]>`
    SELECT c.id,c.name,c.icon_key,c.archived_at IS NOT NULL is_archived,coalesce(sum(t.amount_idr),0)::text expense_idr
    FROM public.categories c LEFT JOIN public.transactions t ON t.category_id=c.id AND t.user_id=${owner.id}::uuid
      AND t.type='expense' AND t.transaction_date>=${from}::date AND t.transaction_date<${from}::date+interval '1 month'
    WHERE c.parent_id IS NULL GROUP BY c.id HAVING c.archived_at IS NULL OR sum(t.amount_idr)>0
    ORDER BY coalesce(sum(t.amount_idr),0) DESC,c.name,c.id`;
  const total=BigInt(sums.expense_idr),previous=BigInt(sums.previous_month_expense_idr);
  const comparison=previous===0n?{status:total===0n?"no_expense":"no_baseline",change_percent:null}:
    {status:"available",change_percent:percentage(total-previous,previous)};
  return {month,timezone:owner.timezone,...sums,comparison,is_current_month:month===current,
    categories:rows.map(c=>({...c,percentage:percentage(BigInt(c.expense_idr),total)}))};
}
export async function monthlyResponse(tx:Tx,owner:Owner,req:Request){
  const params=new URL(req.url).searchParams;
  if([...params.keys()].some(k=>k!=="month")||params.getAll("month").length>1)invalid();
  return {data:await monthly(tx,owner,params.get("month")??owner.today.slice(0,7)),meta:{as_of:owner.as_of}};
}
export async function expenseHistory(tx:Tx,owner:Owner) {
  const data=await tx.$queryRaw<{month:string;expense_idr:string}[]>`
    WITH first_month AS (SELECT date_trunc('month',least((${owner.created_at}::timestamptz AT TIME ZONE ${owner.timezone})::date,
      (SELECT min(transaction_date) FROM public.transactions WHERE user_id=${owner.id}::uuid))) AS start),
    sums AS (SELECT date_trunc('month',transaction_date) AS month,sum(amount_idr) AS expense
      FROM public.transactions WHERE user_id=${owner.id}::uuid AND type='expense' GROUP BY 1)
    SELECT to_char(m,'YYYY-MM') AS month,coalesce(s.expense,0)::text expense_idr FROM first_month
    CROSS JOIN LATERAL generate_series(start,date_trunc('month',${owner.today}::date),interval '1 month') m
    LEFT JOIN sums s ON s.month=m ORDER BY m`;
  return {data,meta:{as_of:owner.as_of}};
}
export async function dashboard(tx:Tx,owner:Owner) {
  const month=owner.today.slice(0,7), report=await monthly(tx,owner,month);
  const [period]=await tx.$queryRaw<{from:string;to:string}[]>`SELECT ${month+"-01"}::text AS "from",
    to_char(${month+"-01"}::date+interval '1 month'-interval '1 day','YYYY-MM-DD') AS "to"`;
  return {data:{balance:await balance(tx,owner.id),period:{...period,timezone:owner.timezone},
    summary:{income_idr:report.income_idr,expense_idr:report.expense_idr},
    expense_categories:report.categories.filter(c=>BigInt(c.expense_idr)>0n),
    recent_transactions:await recent(tx,owner.id)},meta:{as_of:owner.as_of}};
}
