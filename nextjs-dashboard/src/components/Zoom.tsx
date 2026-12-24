"use client";

import Image from "next/image";
import { Maximize2, X } from "lucide-react";
import { useRef } from "react";
import { useI18n } from "@/lib/i18n";
import s from "./site.module.css";

/** Diagram or figure that opens at reading size in a dialog. */
export function ZoomImage({ src, alt, width, height, eager }: { src: string; alt: string; width: number; height: number; eager?: boolean }) {
  const { t } = useI18n();
  const loading = eager ? "eager" : "lazy";
  const dialog = useRef<HTMLDialogElement>(null);
  return (
    <>
      <button type="button" className={s.zoom} onClick={() => dialog.current?.showModal()} aria-label={`${t.common.zoom} : ${alt}`}>
        <Image src={src} alt={alt} width={width} height={height} loading={loading} />
        <span className={s.zoomHint}><Maximize2 size={16} aria-hidden />{t.common.zoom}</span>
      </button>
      <dialog ref={dialog} className={s.dialog} aria-label={alt} onClick={(e) => { if (e.target === e.currentTarget) e.currentTarget.close(); }}>
        <div className={s.dialogBar}>
          <p>{alt}</p>
          <a href={src} target="_blank" rel="noreferrer">{t.common.openFull}</a>
          <button type="button" onClick={() => dialog.current?.close()} aria-label={t.common.close}><X size={20} aria-hidden /></button>
        </div>
        <div className={s.dialogBody} dir="ltr">
          <Image src={src} alt="" width={width} height={height} loading={loading} />
        </div>
      </dialog>
    </>
  );
}
