import GLib from "gi://GLib"
import { execAsync } from "ags/process"
import type { StatusJson, TailscaleStatus } from "../types"

export const sh = (cmd: string) => `bash -lc ${JSON.stringify(cmd)}`
const profileBin = `/etc/profiles/per-user/${GLib.get_user_name()}/bin`
export const command = (name: string) => `${profileBin}/${name}`
export const run = async (cmd: string) => {
  try {
    await execAsync(sh(cmd))
  } catch (error) {
    console.error(`Command failed: ${cmd}`, error)
  }
}

export const parseArray = <T>(raw: string): Array<T> => {
  try {
    const value = JSON.parse(raw)
    return Array.isArray(value) ? value : []
  } catch {
    return []
  }
}

export const parseStatus = (raw: string): StatusJson => {
  try {
    return JSON.parse(raw)
  } catch {
    return {}
  }
}

export const parseTailscaleStatus = (raw: string): TailscaleStatus => {
  try {
    return JSON.parse(raw)
  } catch {
    return { BackendState: "Unavailable" }
  }
}
