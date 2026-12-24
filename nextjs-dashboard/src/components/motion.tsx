"use client";

import { animate, motion, useInView, useReducedMotion, type Variants } from "framer-motion";
import { useEffect, useRef } from "react";

export const EASE = [0.22, 0.8, 0.3, 1] as const;

export const group: Variants = { hidden: {}, shown: { transition: { staggerChildren: 0.07 } } };
export const rise: Variants = {
  hidden: { opacity: 0, y: 20 },
  shown: { opacity: 1, y: 0, transition: { duration: 0.55, ease: EASE } },
};

/** Reveals its <Item> children one after the other when scrolled into view. */
export function Group({ className, as = "div", children }: { className?: string; as?: "div" | "ul" | "ol" | "dl"; children: React.ReactNode }) {
  const Tag = motion[as];
  return (
    <Tag className={className} variants={group} initial="hidden" whileInView="shown" viewport={{ once: true, amount: 0.2 }}>
      {children}
    </Tag>
  );
}

export function Item({ className, as = "div", children }: { className?: string; as?: "div" | "li" | "p" | "h2"; children: React.ReactNode }) {
  const Tag = motion[as];
  return (
    <Tag className={className} variants={rise}>
      {children}
    </Tag>
  );
}

/** Counts up once, the first time it is seen. The final value is in the HTML from the start. */
export function Counter({ value, format }: { value: number; format: (v: number) => string }) {
  const ref = useRef<HTMLSpanElement>(null);
  const done = useRef(false);
  const seen = useInView(ref, { once: true, amount: 0.5 });
  const calm = useReducedMotion();

  useEffect(() => {
    const node = ref.current;
    if (!node) return;
    if (done.current || calm) {
      node.textContent = format(value);
      return;
    }
    if (!seen) return;
    const run = animate(0, value, {
      duration: 1.3,
      ease: EASE,
      onUpdate: (v) => { node.textContent = format(v); },
      onComplete: () => { done.current = true; node.textContent = format(value); },
    });
    return () => run.stop();
  }, [seen, calm, value, format]);

  return <span ref={ref}>{format(value)}</span>;
}
