#!/usr/bin/env node

import { writeFile } from "node:fs/promises";

const notionToken = process.env.NOTION_TOKEN;
const pageID = process.env.NOTION_PAGE_ID || "54a15ea0-9470-401c-924d-92ec468d4aaa";
const outputPath =
  process.env.OUTPUT_PATH ||
  new URL("../DailyWordsWatch/VocabularySource.json", import.meta.url).pathname;
const publicOutputPath =
  process.env.PUBLIC_OUTPUT_PATH ||
  new URL("../public/VocabularySource.json", import.meta.url).pathname;

if (!notionToken) {
  console.error("Missing NOTION_TOKEN.");
  console.error("Create a Notion integration, share the English words page with it, then run:");
  console.error("NOTION_TOKEN=secret_xxx node Scripts/sync-notion-words.mjs");
  process.exit(1);
}

const palettes = ["coral", "mint", "blue", "gold", "plum", "teal"];

async function notion(path) {
  const response = await fetch(`https://api.notion.com/v1${path}`, {
    headers: {
      Authorization: `Bearer ${notionToken}`,
      "Notion-Version": "2022-06-28"
    }
  });

  if (!response.ok) {
    const body = await response.text();
    throw new Error(`Notion API ${response.status}: ${body}`);
  }

  return response.json();
}

async function readBlocks(blockID) {
  const blocks = [];
  let cursor;

  do {
    const query = cursor ? `?start_cursor=${encodeURIComponent(cursor)}` : "";
    const page = await notion(`/blocks/${blockID}/children${query}`);
    blocks.push(...page.results);
    cursor = page.has_more ? page.next_cursor : undefined;
  } while (cursor);

  const nested = [];
  for (const block of blocks) {
    nested.push(block);
    if (block.has_children) {
      nested.push(...(await readBlocks(block.id)));
    }
  }

  return nested;
}

function textOf(block) {
  const value = block[block.type];
  const richText = value?.rich_text || value?.title || [];
  if (!Array.isArray(richText)) return "";
  return richText.map((piece) => piece.plain_text || "").join("").trim();
}

function cleanText(value) {
  return value
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/\*\*/g, "")
    .replace(/^[\s•\-\d.)\t]+/, "")
    .replace(/\s+/g, " ")
    .trim();
}

function parseLine(line, index) {
  const cleaned = cleanText(line);
  if (!cleaned || cleaned.length < 2) return undefined;
  if (/^(scale unit|milli|micro|nano|pico|femto|atto|kilo|mega|giga|terra)$/i.test(cleaned)) {
    return undefined;
  }

  const match =
    cleaned.match(/^(.+?)\s+(?:-|–|—|:|：)\s+(.+)$/) ||
    cleaned.match(/^([A-Za-z][A-Za-z'’./ -]{1,48}?)\s+([\u3400-\u9fff].+)$/);

  if (!match) return undefined;

  const term = match[1].trim();
  const meaning = match[2].trim();
  if (!/[A-Za-z]/.test(term) || meaning.length < 1) return undefined;
  if (term.split(/\s+/).length > 6) return undefined;

  return {
    id: slug(term),
    term,
    partOfSpeech: "word",
    meaning,
    pronunciation: "",
    example: "",
    palette: palettes[index % palettes.length]
  };
}

function slug(value) {
  return value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "");
}

const blocks = await readBlocks(pageID);
const candidates = blocks
  .flatMap((block) => textOf(block).split(/\n+/))
  .map((line, index) => parseLine(line, index))
  .filter(Boolean);

const seen = new Set();
const words = candidates.filter((word) => {
  if (!word.id || seen.has(word.id)) return false;
  seen.add(word.id);
  return true;
});

const payload = {
  source: {
    type: "notion-page-export",
    title: "English words",
    notionPageID: pageID,
    notionURL: `https://www.notion.so/${pageID.replaceAll("-", "")}`,
    exportedAt: new Date().toISOString()
  },
  words
};

const output = `${JSON.stringify(payload, null, 2)}\n`;

await writeFile(outputPath, output);
await writeFile(publicOutputPath, output);
console.log(`Synced ${words.length} words to ${outputPath}`);
console.log(`Updated hosted copy at ${publicOutputPath}`);
