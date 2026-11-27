import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase-server";

/** Printable pages: same sign-in check as the app, but no sidebar and no padding. */
export default async function PrintLayout({ children }: { children: React.ReactNode }) {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  const { data: profile } = await supabase.from("profiles").select("is_active").eq("id", user.id).single();
  if (!profile || !profile.is_active) {
    await supabase.auth.signOut();
    redirect("/login");
  }

  return <>{children}</>;
}
