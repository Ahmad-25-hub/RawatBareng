import { redirect } from "next/navigation";

/**
 * Alamat lama menu "Jadwal kontrol". Halaman aslinya di /jadwal-kontrol
 * sesuai dokumen; alamat ini hanya meneruskan supaya tautan lama tidak rusak.
 */
export default function Page() {
  redirect("/jadwal-kontrol");
}
