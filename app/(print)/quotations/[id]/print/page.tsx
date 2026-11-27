import type { Metadata } from "next";
import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase-server";
import { QUOTATION_COLUMNS, type QuotationRow } from "@/lib/quotations";
import {
  QUOTATION_AREA_CATEGORY_COLUMNS,
  QUOTATION_AREA_COLUMNS,
  type QuotationAreaCategoryRow,
  type QuotationAreaRow,
} from "@/lib/quotationAreas";
import {
  QUOTATION_COUNTERTOP_COLUMNS,
  QUOTATION_COUNTERTOP_PART_COLUMNS,
} from "@/lib/countertops";
import {
  buildPaper,
  paramToArea,
  printableAreas,
  type AreaTotalsRow,
  type PaperCountertopInput,
} from "@/lib/quotationPaper";
import { dict } from "@/lib/i18n";
import { QuotationNotFound } from "@/app/(app)/quotations/[id]/QuotationNotFound";
import { PrintToolbar } from "./PrintToolbar";
import { QuotationPaper, type PaperClient, type PaperCompany, type PaperMode } from "./QuotationPaper";

const OFFICE_ROLES = ["admin", "sales_manager", "design_manager", "production_manager", "analyzing_manager"];

type PrintQuotation = QuotationRow & {
  created_by: string | null;
  client: { id: string; full_name: string; phone: string | null; location: string | null } | null;
};

type SearchParams = Promise<{ lang?: string; area?: string }>;

export async function generateMetadata({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: SearchParams;
}): Promise<Metadata> {
  const { id } = await params;
  const { area } = await searchParams;
  const supabase = await createClient();
  const { data } = await supabase.from("quotations").select("code").eq("id", id).maybeSingle();
  const code = (data as { code: string } | null)?.code ?? "";
  const areaName = paramToArea(area);
  // The title becomes the PDF file name.
  return { title: areaName ? `${code} — ${areaName}` : code };
}

export default async function QuotationPrintPage({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: SearchParams;
}) {
  const { id } = await params;
  const { lang, area } = await searchParams;
  const mode: PaperMode = lang === "en" || lang === "ar" ? lang : "both";
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();
  const { data: profile } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user?.id ?? "")
    .single();
  if (!OFFICE_ROLES.includes(profile?.role ?? "")) redirect("/dashboard");

  const { data: quotation } = await supabase
    .from("quotations")
    .select(`${QUOTATION_COLUMNS}, created_by, client:clients(id, full_name, phone, location)`)
    .eq("id", id)
    .maybeSingle();
  if (!quotation) {
    return (
      <div className="mx-auto max-w-3xl p-8">
        <QuotationNotFound />
      </div>
    );
  }
  const q = quotation as unknown as PrintQuotation;

  const [
    { data: areas },
    { data: areaCategories },
    { data: company },
    { data: totals },
    { data: preparer },
    { data: countertops },
  ] = await Promise.all([
      supabase
        .from("quotation_areas")
        .select(QUOTATION_AREA_COLUMNS)
        .eq("quotation_id", id)
        .order("sort_order")
        .order("name"),
      supabase.from("quotation_area_categories").select(QUOTATION_AREA_CATEGORY_COLUMNS).eq("quotation_id", id),
      supabase
        .from("company_settings")
        .select("name_en, name_ar, address_en, address_ar, phone, email, tax_reg_no")
        .limit(1)
        .maybeSingle(),
      supabase.rpc("quotation_area_totals", { p_quotation_id: id }),
      q.created_by
        ? supabase.from("profiles").select("full_name").eq("id", q.created_by).maybeSingle()
        : Promise.resolve({ data: null }),
      supabase
        .from("quotation_countertops")
        .select(`${QUOTATION_COUNTERTOP_COLUMNS}, parts:quotation_countertop_parts(${QUOTATION_COUNTERTOP_PART_COLUMNS})`)
        .eq("quotation_id", id),
  ]);

  const areaRows = (areas ?? []) as unknown as QuotationAreaRow[];
  const paper = buildPaper(
    q,
    areaRows,
    (areaCategories ?? []) as unknown as QuotationAreaCategoryRow[],
    (totals ?? []) as unknown as AreaTotalsRow[],
    paramToArea(area),
    (countertops ?? []) as unknown as PaperCountertopInput[],
  );

  if (!paper && paramToArea(area) !== null && printableAreas(areaRows).length > 0) {
    // The link names an area that is not printable: print the whole quotation instead.
    redirect(`/quotations/${id}/print${lang ? `?lang=${encodeURIComponent(lang)}` : ""}`);
  }

  if (!paper) {
    return (
      <div className="p-8 text-center space-y-4">
        <p className="text-lg">{dict.en.paperNothing}</p>
        <Link href={`/quotations/${id}`} className="btn-ghost inline-block">
          {dict.en.paperBack}
        </Link>
      </div>
    );
  }

  const client: PaperClient | null = q.client
    ? { name: q.client.full_name, phone: q.client.phone, location: q.client.location }
    : null;

  return (
    <div className="paper-page min-h-screen bg-mist py-6 print:py-0">
      <PrintToolbar
        quotationId={id}
        mode={mode}
        area={area ?? ""}
        areaNames={printableAreas(areaRows).map((a) => a.name)}
      />
      <QuotationPaper
        paper={paper}
        mode={mode}
        code={q.code}
        title={q.title}
        issueDate={q.issue_date}
        validUntil={q.valid_until}
        paymentTermsEn={q.payment_terms_en}
        paymentTermsAr={q.payment_terms_ar}
        client={client}
        company={(company ?? null) as PaperCompany | null}
        preparedBy={(preparer as { full_name: string } | null)?.full_name ?? null}
        draft={q.status === "draft"}
      />
    </div>
  );
}
