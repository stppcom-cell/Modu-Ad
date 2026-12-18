// 빛나는 랜덤박스 그림 (직접 그린 SVG: 저작권 문제 없음). 글자·사용자 입력이 들어가지 않는 고정 그림이에요.
import { svgEl } from '../lib/dom.js';

const STAR = 'M0,-9 L2.4,-2.4 L9,0 L2.4,2.4 L0,9 L-2.4,2.4 L-9,0 L-2.4,-2.4Z';
const rays = [0, 45, 90, 135, 180, 225, 270, 315]
  .map((a) => `<polygon points="60,62 55,6 65,6" fill="#ffe27a" opacity=".6" transform="rotate(${a} 60 62)"/>`).join('');
const SVG = `<svg class="mystery-box" viewBox="0 0 120 120" role="img" aria-label="랜덤박스" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <radialGradient id="mbGlow"><stop offset="0" stop-color="#fff3b0" stop-opacity="1"/><stop offset=".6" stop-color="#ffd34d" stop-opacity=".55"/><stop offset="1" stop-color="#ffd34d" stop-opacity="0"/></radialGradient>
    <linearGradient id="mbBody" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8b5cf6"/><stop offset="1" stop-color="#5b21b6"/></linearGradient>
    <linearGradient id="mbLid" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#b79cff"/><stop offset="1" stop-color="#7c3aed"/></linearGradient>
    <linearGradient id="mbRibbon" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe27a"/><stop offset="1" stop-color="#f59e0b"/></linearGradient>
  </defs>
  <g class="mb-rays">${rays}</g>
  <circle class="mb-glow" cx="60" cy="62" r="50" fill="url(#mbGlow)"/>
  <g class="mb-box">
    <rect x="32" y="62" width="56" height="40" rx="5" fill="url(#mbBody)"/>
    <rect x="27" y="48" width="66" height="17" rx="4" fill="url(#mbLid)"/>
    <rect x="54" y="48" width="12" height="54" fill="url(#mbRibbon)"/>
    <ellipse cx="48" cy="42" rx="11" ry="7" fill="url(#mbRibbon)" transform="rotate(-20 48 42)"/>
    <ellipse cx="72" cy="42" rx="11" ry="7" fill="url(#mbRibbon)" transform="rotate(20 72 42)"/>
    <circle cx="60" cy="45" r="4.5" fill="#f59e0b"/>
    <text x="60" y="92" text-anchor="middle" font-size="22" font-weight="900" fill="#fff" stroke="#4c1d95" stroke-width=".8">?</text>
  </g>
  <g fill="#fff6c2" stroke="#ffb400" stroke-width=".8">
    <g transform="translate(18 28)"><path class="mb-star" d="${STAR}"/></g>
    <g transform="translate(104 34)"><path class="mb-star s2" d="${STAR}"/></g>
    <g transform="translate(100 96)"><path class="mb-star s3" d="${STAR}"/></g>
    <g transform="translate(16 90)"><path class="mb-star s4" d="${STAR}"/></g>
  </g>
</svg>`;

export const mysteryBox = () => svgEl(SVG);
