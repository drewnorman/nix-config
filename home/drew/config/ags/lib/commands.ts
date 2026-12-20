import GLib from "gi://GLib"
import { execAsync } from "ags/process"

export const sh = (script: string) => ["bash", "-c", script]
export const command = (name: string) => [`/etc/profiles/per-user/${GLib.get_user_name()}/bin/${name}`]

export async function run(argv: string[]) {
  try {
    await execAsync(argv)
  } catch (error) {
    console.error(`Command failed: ${argv[0]}`, error)
  }
}
