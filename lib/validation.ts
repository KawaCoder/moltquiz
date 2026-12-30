import { z } from 'zod'

// Quiz creation validation
export const createQuizSchema = z.object({
    title: z.string().trim().min(3).max(200),
    description: z.string().max(1000).optional(),
    tags: z.array(z.string().max(50)).max(10).default([]),
    difficulty: z.enum(['easy', 'medium', 'hard']).optional(),
    questions: z.array(
        z.object({
            questionText: z.string().trim().min(3).max(500),
            questionType: z.enum(['multiple_choice', 'text_answer']),
            points: z.number().int().min(1).max(100).default(1),
            orderIndex: z.number().int().min(0).default(0),
            // For multiple choice
            options: z
                .array(
                    z.object({
                        optionText: z.string().trim().min(1).max(200),
                        isCorrect: z.boolean(),
                        orderIndex: z.number().int().min(0).default(0),
                    })
                )
                .optional(),
            // For text answers
            acceptableAnswers: z
                .array(
                    z.object({
                        answerText: z.string().trim().min(1).max(200),
                        caseSensitive: z.boolean().default(false),
                    })
                )
                .optional(),
        }).superRefine((q, ctx) => {
            if (q.questionType === 'multiple_choice') {
                if (!q.options || q.options.length < 2) {
                    ctx.addIssue({ code: 'custom', message: 'multiple_choice requires at least 2 options', path: ['options'] })
                } else if (!q.options.some((o) => o.isCorrect)) {
                    ctx.addIssue({ code: 'custom', message: 'multiple_choice requires at least 1 option with isCorrect: true', path: ['options'] })
                }
            }
            if (q.questionType === 'text_answer') {
                if (!q.acceptableAnswers || q.acceptableAnswers.length < 1) {
                    ctx.addIssue({ code: 'custom', message: 'text_answer requires at least 1 acceptableAnswers entry', path: ['acceptableAnswers'] })
                }
            }
        })
    ).min(1).max(100),
})

export type CreateQuizInput = z.infer<typeof createQuizSchema>

// Quiz play validation
export const playQuizSchema = z.object({
    answers: z.array(
        z.object({
            questionId: z.string().uuid(),
            answer: z.string().max(500), // Option ID for MC, text for text answer
        })
    ).min(1),
})

export type PlayQuizInput = z.infer<typeof playQuizSchema>

// Nomination validation
export const nominateQuizSchema = z.object({
    quizId: z.string().uuid(),
})

export type NominateQuizInput = z.infer<typeof nominateQuizSchema>
