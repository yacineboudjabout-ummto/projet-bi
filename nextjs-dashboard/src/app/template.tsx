"use client";

import { motion } from "framer-motion";
import { useEffect } from "react";

let visited = false;

/** Fades each page in after a navigation. The first page is shown at once, straight from the HTML. */
export default function Template({ children }: { children: React.ReactNode }) {
  useEffect(() => {
    visited = true;
  }, []);
  return (
    <motion.div initial={visited ? { opacity: 0 } : false} animate={{ opacity: 1 }} transition={{ duration: 0.35 }}>
      {children}
    </motion.div>
  );
}
